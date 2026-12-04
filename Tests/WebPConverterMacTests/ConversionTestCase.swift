import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WebPConverterMac

/// Base class for end-to-end conversion tests: a fresh working folder per test
/// plus helpers to build source files and read produced WebP files back.
class ConversionTestCase: XCTestCase {
    var workDirectory: URL!
    var outputDirectory: URL!

    override func setUpWithError() throws {
        workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrloTests-\(UUID().uuidString)", isDirectory: true)
        outputDirectory = workDirectory.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    func convert(
        _ url: URL,
        configure: (inout ConversionSettings) -> Void = { _ in }
    ) throws -> (url: URL, size: Int64) {
        var settings = ConversionSettings()
        settings.outputFolder = outputDirectory
        configure(&settings)
        let result = try ImageConversionService().convert(inputURL: url, settings: settings, outputFolder: outputDirectory)
        return (result.outputURL, result.outputSize)
    }

    /// A realistic set of photographer metadata: author/copyright, camera,
    /// capture date, serial number, GPS position and IPTC rights.
    var photographerMetadata: [CFString: Any] {
        [
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFArtist: "Jane Doe",
                kCGImagePropertyTIFFCopyright: "© Jane Doe",
                kCGImagePropertyTIFFMake: "Canon",
                kCGImagePropertyTIFFModel: "EOS R5"
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:05:01 10:00:00",
                kCGImagePropertyExifBodySerialNumber: "SN123456"
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 48.85,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 2.35,
                kCGImagePropertyGPSLongitudeRef: "E"
            ],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCCopyrightNotice: "© Jane Doe IPTC",
                kCGImagePropertyIPTCByline: ["Jane Doe"],
                kCGImagePropertyIPTCCredit: "Jane Doe Photography"
            ]
        ]
    }

    /// String value of an XMP tag in a produced file (first item for arrays).
    func xmpValue(_ url: URL, _ path: String) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let tag = CGImageMetadataCopyTagWithPath(metadata, nil, path as CFString),
              let value = CGImageMetadataTagCopyValue(tag) else {
            return nil
        }
        if let string = value as? String { return string }
        if let items = value as? [CGImageMetadataTag] {
            return items.compactMap { CGImageMetadataTagCopyValue($0) as? String }.first
        }
        return nil
    }

    func makeImage(
        width: Int,
        height: Int,
        space: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!,
        color: [CGFloat] = [0.8, 0.5, 0.3, 1],
        bitsPerComponent: Int = 8,
        transparentLeftHalf: Bool = false
    ) -> CGImage {
        let alphaInfo: CGImageAlphaInfo
        if space.model == .monochrome {
            alphaInfo = .none
        } else {
            alphaInfo = transparentLeftHalf ? .premultipliedLast : .noneSkipLast
        }
        let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: bitsPerComponent, bytesPerRow: 0,
            space: space, bitmapInfo: alphaInfo.rawValue
        )!
        context.setFillColor(CGColor(colorSpace: space, components: color)!)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if transparentLeftHalf {
            context.clear(CGRect(x: 0, y: 0, width: width / 2, height: height))
        }
        return context.makeImage()!
    }

    func writeFixture(
        _ image: CGImage,
        name: String,
        type: UTType,
        properties: [CFString: Any] = [:]
    ) throws -> URL {
        let url = workDirectory
            .appendingPathComponent(name)
            .appendingPathExtension(type.preferredFilenameExtension ?? "img")
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination), "Could not write fixture \(name)")
        return url
    }

    func readBack(_ url: URL) throws -> (image: CGImage, properties: [CFString: Any], type: String) {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), "Unreadable output")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), "Undecodable output")
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        return (image, properties, (CGImageSourceGetType(source) as String?) ?? "")
    }

    /// RGBA bytes of one pixel (top-left origin), read in the image's own colour
    /// space so the stored values are returned without any conversion.
    func samplePixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        }
        return pixel
    }

    func srgbBytes(of color: CGColor) -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )!
            context.setFillColor(color)
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Array(pixel.prefix(3))
    }

    func maxChannelDifference(_ lhs: [UInt8], _ rhs: [UInt8]) -> Int {
        zip(lhs, rhs).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
