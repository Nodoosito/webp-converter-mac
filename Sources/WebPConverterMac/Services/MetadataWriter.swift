import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Builds the EXIF and XMP payloads embedded in the WebP output.
///
/// The converted pixels are already upright and possibly resized, so the
/// orientation and pixel-dimension tags of the source are rewritten to match.
enum MetadataWriter {
    struct Payload {
        var exif: Data?
        var xmp: Data?
    }

    static func payload(
        from source: CGImageSource,
        properties: [CFString: Any],
        outputSize: CGSize
    ) -> Payload {
        Payload(
            exif: exifPayload(from: properties, outputSize: outputSize),
            xmp: xmpPayload(from: source)
        )
    }

    // MARK: XMP

    private static let staleXMPPaths = [
        "tiff:Orientation",
        "tiff:ImageWidth",
        "tiff:ImageLength",
        "exif:PixelXDimension",
        "exif:PixelYDimension"
    ]

    static func xmpPayload(from source: CGImageSource) -> Data? {
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let mutable = CGImageMetadataCreateMutableCopy(metadata) else {
            return nil
        }
        for path in staleXMPPaths {
            CGImageMetadataRemoveTagWithPath(mutable, nil, path as CFString)
        }
        guard let tags = CGImageMetadataCopyTags(mutable) as? [CGImageMetadataTag], !tags.isEmpty else {
            return nil
        }
        return CGImageMetadataCreateXMPData(mutable, nil) as Data?
    }

    // MARK: EXIF

    /// WebP's EXIF chunk holds a raw TIFF-structured EXIF block. ImageIO has no
    /// API that returns one directly, so we let it write a 1×1 JPEG carrying the
    /// dictionaries and lift the payload out of its APP1 "Exif" segment.
    static func exifPayload(from properties: [CFString: Any], outputSize: CGSize) -> Data? {
        var exifProperties: [CFString: Any] = [:]

        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            exifProperties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = Int(outputSize.width)
            exif[kCGImagePropertyExifPixelYDimension] = Int(outputSize.height)
            exifProperties[kCGImagePropertyExifDictionary] = exif
        }
        if let gps = properties[kCGImagePropertyGPSDictionary] {
            exifProperties[kCGImagePropertyGPSDictionary] = gps
        }
        guard !exifProperties.isEmpty else { return nil }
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
}
