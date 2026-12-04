import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Builds the EXIF and XMP payloads embedded in the WebP output, filtered by
/// the chosen `MetadataPolicy`.
///
/// The converted pixels are already upright and possibly resized, so the
/// orientation and pixel-dimension tags are rewritten to match the output.
enum MetadataWriter {
    struct Payload {
        var exif: Data?
        var xmp: Data?
    }

    static func payload(
        from source: CGImageSource,
        properties: [CFString: Any],
        outputSize: CGSize,
        policy: MetadataPolicy
    ) -> Payload? {
        guard policy != .none else { return nil }
        return Payload(
            exif: exifPayload(from: exifProperties(properties, policy: policy), outputSize: outputSize),
            xmp: xmpPayload(from: source, policy: policy)
        )
    }

    // MARK: - Policy filtering

    private static let serialNumberKeys: [CFString] = [
        kCGImagePropertyExifBodySerialNumber,
        kCGImagePropertyExifLensSerialNumber
    ]

    /// TIFF / EXIF / GPS dictionaries kept for `policy`.
    static func exifProperties(_ properties: [CFString: Any], policy: MetadataPolicy) -> [CFString: Any] {
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        var kept: [CFString: Any] = [:]

        switch policy {
        case .none:
            break
        case .copyrightOnly:
            let rights = tiff?.filter { $0.key == kCGImagePropertyTIFFArtist || $0.key == kCGImagePropertyTIFFCopyright }
            if let rights, !rights.isEmpty {
                kept[kCGImagePropertyTIFFDictionary] = rights
            }
        case .allButLocation, .all:
            if let tiff {
                kept[kCGImagePropertyTIFFDictionary] = tiff
            }
            if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                if policy == .allButLocation {
                    serialNumberKeys.forEach { exif[$0] = nil }
                }
                kept[kCGImagePropertyExifDictionary] = exif
            }
            if policy == .all, let gps = properties[kCGImagePropertyGPSDictionary] {
                kept[kCGImagePropertyGPSDictionary] = gps
            }
        }
        return kept
    }

    /// XMP paths kept by "copyright and author".
    private static let copyrightPaths: Set<String> = [
        "dc:rights", "dc:creator",
        "xmpRights:Marked", "xmpRights:WebStatement", "xmpRights:UsageTerms", "xmpRights:Owner",
        "photoshop:Credit", "photoshop:Source", "photoshop:AuthorsPosition",
        "Iptc4xmpCore:CreatorContactInfo",
        "tiff:Artist", "tiff:Copyright"
    ]

    /// Namespaces ImageIO mirrors from EXIF into XMP; the EXIF chunk already
    /// carries them, so writing them twice would only add weight.
    private static let exifMirrorNamespaces: Set<String> = ["exif", "exifEX", "tiff"]

    /// Serial numbers that can identify the photographer's gear.
    private static let serialNumberPaths: Set<String> = [
        "exifEX:BodySerialNumber", "exifEX:LensSerialNumber", "aux:SerialNumber", "aux:LensSerialNumber"
    ]

    static func keepsXMPTag(prefix: String, name: String, policy: MetadataPolicy) -> Bool {
        let path = "\(prefix):\(name)"
        switch policy {
        case .none:
            return false
        case .copyrightOnly:
            return copyrightPaths.contains(path)
        case .allButLocation:
            return !exifMirrorNamespaces.contains(prefix) && !serialNumberPaths.contains(path)
        case .all:
            return !exifMirrorNamespaces.contains(prefix)
        }
    }

    // MARK: - XMP

    static func xmpPayload(from source: CGImageSource, policy: MetadataPolicy) -> Data? {
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else {
            return nil
        }

        let output = CGImageMetadataCreateMutable()
        var keptCount = 0
        for tag in tags {
            guard let prefix = CGImageMetadataTagCopyPrefix(tag) as String?,
                  let name = CGImageMetadataTagCopyName(tag) as String?,
                  keepsXMPTag(prefix: prefix, name: name, policy: policy) else {
                continue
            }
            if let namespace = CGImageMetadataTagCopyNamespace(tag) {
                // Required for namespaces ImageIO does not predefine.
                CGImageMetadataRegisterNamespaceForPrefix(output, namespace, prefix as CFString, nil)
            }
            if CGImageMetadataSetTagWithPath(output, nil, "\(prefix):\(name)" as CFString, tag) {
                keptCount += 1
            }
        }

        guard keptCount > 0 else { return nil }
        return CGImageMetadataCreateXMPData(output, nil) as Data?
    }

    // MARK: - EXIF

    /// WebP's EXIF chunk holds a raw TIFF-structured EXIF block. ImageIO has no
    /// API that returns one directly, so we let it write a 1×1 JPEG carrying the
    /// dictionaries and lift the payload out of its APP1 "Exif" segment.
    static func exifPayload(from dictionaries: [CFString: Any], outputSize: CGSize) -> Data? {
        guard !dictionaries.isEmpty else { return nil }
        var exifProperties = dictionaries

        if var tiff = exifProperties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            exifProperties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = exifProperties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = Int(outputSize.width)
            exif[kCGImagePropertyExifPixelYDimension] = Int(outputSize.height)
            exifProperties[kCGImagePropertyExifDictionary] = exif
        }
        exifProperties[kCGImagePropertyOrientation] = 1

        let jpeg = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil),
              let pixel = onePixelImage() else {
            return nil
        }
        CGImageDestinationAddImage(destination, pixel, exifProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination),
              let payload = app1ExifPayload(in: jpeg as Data) else {
            return nil
        }

        // The JPEG writer stamps its own 1×1 size into the EXIF block,
        // overriding ours, so the real output size is written back afterwards.
        return rewritingPixelDimensions(
            in: payload,
            width: Int(outputSize.width),
            height: Int(outputSize.height)
        )
    }

    private static func onePixelImage() -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        return context.makeImage()
    }

    /// Walks the JPEG markers up to the start of scan and returns the bytes of
    /// the first APP1 segment that starts with the "Exif\0\0" signature.
    private static func app1ExifPayload(in jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        let signature: [UInt8] = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00]
        var index = 2 // after SOI (FF D8)

        while index + 4 <= bytes.count, bytes[index] == 0xFF {
            let marker = bytes[index + 1]
            if marker == 0xDA || marker == 0xD9 { break } // start of scan / end of image
            let length = Int(bytes[index + 2]) << 8 | Int(bytes[index + 3])
            let start = index + 4
            let end = index + 2 + length
            guard length >= 2, end <= bytes.count else { break }

            if marker == 0xE1, end - start > signature.count,
               Array(bytes[start..<(start + signature.count)]) == signature {
                return Data(bytes[(start + signature.count)..<end])
            }
            index = end
        }
        return nil
    }

    /// Rewrites the EXIF PixelXDimension / PixelYDimension entries of a
    /// TIFF-structured EXIF block in place. Leaves the block untouched if it
    /// cannot be parsed.
    static func rewritingPixelDimensions(in exif: Data, width: Int, height: Int) -> Data {
        var bytes = [UInt8](exif)
        guard bytes.count >= 8 else { return exif }

        let littleEndian: Bool
        switch (bytes[0], bytes[1]) {
        case (0x49, 0x49): littleEndian = true   // "II"
        case (0x4D, 0x4D): littleEndian = false  // "MM"
        default: return exif
        }

        func read(_ offset: Int, _ length: Int) -> Int? {
            guard offset >= 0, offset + length <= bytes.count else { return nil }
            let slice = bytes[offset..<(offset + length)]
            let ordered = littleEndian ? Array(slice.reversed()) : Array(slice)
            return ordered.reduce(0) { $0 << 8 | Int($1) }
        }

        func write(_ value: Int, _ offset: Int, _ length: Int) {
            guard offset >= 0, offset + length <= bytes.count else { return }
            for index in 0..<length {
                let shift = littleEndian ? index * 8 : (length - 1 - index) * 8
                bytes[offset + index] = UInt8((value >> shift) & 0xFF)
            }
        }

        func entryOffsets(ofDirectoryAt offset: Int) -> [Int] {
            guard let count = read(offset, 2), count < 1000 else { return [] }
            return (0..<count).map { offset + 2 + $0 * 12 }.filter { $0 + 12 <= bytes.count }
        }

        guard let firstDirectory = read(4, 4),
              let exifPointer = entryOffsets(ofDirectoryAt: firstDirectory).first(where: { read($0, 2) == 0x8769 }),
              let exifDirectory = read(exifPointer + 8, 4) else {
            return exif
        }

        for entry in entryOffsets(ofDirectoryAt: exifDirectory) {
            guard let tag = read(entry, 2), tag == 0xA002 || tag == 0xA003 else { continue }
            let value = tag == 0xA002 ? width : height
            switch read(entry + 2, 2) {
            case 3: write(value, entry + 8, 2)   // SHORT
            case 4: write(value, entry + 8, 4)   // LONG
            default: break
            }
        }
        return Data(bytes)
    }
}
