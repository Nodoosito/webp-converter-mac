import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WebPConverterMac

/// End-to-end tests of the conversion engine: build real source files, convert
/// them, then read the produced WebP back with ImageIO and check the result.
final class ConversionTests: XCTestCase {
    private var workDirectory: URL!
    private var outputDirectory: URL!

    override func setUpWithError() throws {
        workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrloTests-\(UUID().uuidString)", isDirectory: true)
        outputDirectory = workDirectory.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    // MARK: - Format & geometry

    func testJPEGBecomesAValidWebP() throws {
        let source = try writeFixture(makeImage(width: 800, height: 600), name: "photo", type: .jpeg)

        let result = try convert(source)
        let output = try readBack(result.url)

        XCTAssertEqual(output.type, UTType.webP.identifier)
        XCTAssertEqual(output.image.width, 800)
        XCTAssertEqual(output.image.height, 600)
        XCTAssertEqual(result.url.pathExtension, "webp")
        XCTAssertGreaterThan(result.size, 0)
    }

    func testResizeByWidthKeepsAspectRatio() throws {
        let source = try writeFixture(makeImage(width: 800, height: 600), name: "photo", type: .jpeg)

        let result = try convert(source) { settings in
            settings.resizeSettings.mode = .width
            settings.resizeSettings.width = 400
            settings.resizeSettings.keepAspectRatio = true
        }
        let output = try readBack(result.url)

        XCTAssertEqual(output.image.width, 400)
        XCTAssertEqual(output.image.height, 300)
    }

    func testEXIFOrientationIsAppliedToThePixels() throws {
        // Stored 400×200, tagged "rotate 90° CW" → displayed 200×400.
        let source = try writeFixture(
            makeImage(width: 400, height: 200),
            name: "portrait",
            type: .jpeg,
            properties: [kCGImagePropertyOrientation: 6]
        )

        let output = try readBack(try convert(source).url)

        XCTAssertEqual(output.image.width, 200)
        XCTAssertEqual(output.image.height, 400)
        let orientation = (output.properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        XCTAssertEqual(orientation, 1, "Pixels are already upright; no rotation tag may remain")
    }

    func testOutputNamesNeverOverwriteExistingFiles() throws {
        let source = try writeFixture(makeImage(width: 64, height: 64), name: "photo", type: .jpeg)

        let first = try convert(source)
        let second = try convert(source)

        XCTAssertEqual(first.url.lastPathComponent, "photo.webp")
        XCTAssertEqual(second.url.lastPathComponent, "photo (1).webp")
    }

    // MARK: - Pixels & colour

    func testPNGTransparencyIsPreserved() throws {
        let source = try writeFixture(
            makeImage(width: 200, height: 100, transparentLeftHalf: true),
            name: "logo",
            type: .png
        )

        let output = try readBack(try convert(source).url)

        XCTAssertLessThan(samplePixel(output.image, x: 20, y: 50)[3], 10, "Left half must stay transparent")
        XCTAssertGreaterThan(samplePixel(output.image, x: 180, y: 50)[3], 245, "Right half must stay opaque")
    }

    func testWideGamutSourceIsConvertedToSRGB() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let components: [CGFloat] = [0.9, 0.3, 0.1, 1]
        let source = try writeFixture(
            makeImage(width: 64, height: 64, space: p3, color: components),
            name: "p3",
            type: .png
        )

        let expected = srgbBytes(of: try XCTUnwrap(CGColor(colorSpace: p3, components: components)))
        let naive = components.prefix(3).map { UInt8(($0 * 255).rounded()) }
        XCTAssertGreaterThan(maxChannelDifference(expected, naive), 12, "Fixture must differ between P3 and sRGB")

        let output = try readBack(try convert(source).url)
        let pixel = samplePixel(output.image, x: 32, y: 32)

        XCTAssertLessThanOrEqual(maxChannelDifference(Array(pixel.prefix(3)), expected), 8,
                                 "P3 colours must be converted to sRGB, not reinterpreted")
    }

    func testSixteenBitTIFFConverts() throws {
        let source = try writeFixture(
            makeImage(width: 300, height: 200, bitsPerComponent: 16),
            name: "scan",
            type: .tiff
        )

        let output = try readBack(try convert(source).url)

        XCTAssertEqual(output.image.width, 300)
        XCTAssertEqual(output.image.height, 200)
    }

    func testGrayscaleSourceConverts() throws {
        let gray = try XCTUnwrap(CGColorSpace(name: CGColorSpace.genericGrayGamma2_2))
        let source = try writeFixture(
            makeImage(width: 120, height: 80, space: gray, color: [0.5, 1]),
            name: "bw",
            type: .png
        )

        let output = try readBack(try convert(source).url)
        let pixel = samplePixel(output.image, x: 60, y: 40)

        XCTAssertEqual(output.image.width, 120)
        XCTAssertLessThanOrEqual(maxChannelDifference([pixel[0]], [pixel[1]]), 3, "Gray must stay neutral")
        XCTAssertLessThanOrEqual(maxChannelDifference([pixel[1]], [pixel[2]]), 3, "Gray must stay neutral")
    }

    // MARK: - Metadata

    func testMetadataIsRemovedByDefault() throws {
        let source = try writeFixture(makeImage(width: 320, height: 240), name: "geo", type: .jpeg,
                                      properties: photographerMetadata)

        let output = try readBack(try convert(source).url)

        XCTAssertNil(output.properties[kCGImagePropertyGPSDictionary], "GPS must be stripped")
        let tiff = output.properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        XCTAssertNil(tiff?[kCGImagePropertyTIFFArtist])
    }

    func testMetadataIsKeptWhenRequested() throws {
        let source = try writeFixture(makeImage(width: 320, height: 240), name: "geo", type: .jpeg,
                                      properties: photographerMetadata)

        let result = try convert(source) { $0.removeMetadata = false }
        let output = try readBack(result.url)

        let tiff = output.properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = output.properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFArtist] as? String, "Jane Doe")
        XCTAssertEqual(tiff?[kCGImagePropertyTIFFCopyright] as? String, "© Jane Doe")
        XCTAssertEqual(exif?[kCGImagePropertyExifDateTimeOriginal] as? String, "2026:05:01 10:00:00")
        XCTAssertNotNil(output.properties[kCGImagePropertyGPSDictionary], "GPS kept when everything is kept")
        if let width = exif?[kCGImagePropertyExifPixelXDimension] as? Int {
            XCTAssertEqual(width, 320, "EXIF dimensions must describe the output, not a placeholder")
        }
    }

    // MARK: - Helpers

    private var photographerMetadata: [CFString: Any] {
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
            ]
        ]
    }

    private func convert(
        _ url: URL,
        configure: (inout ConversionSettings) -> Void = { _ in }
    ) throws -> (url: URL, size: Int64) {
        var settings = ConversionSettings()
        settings.outputFolder = outputDirectory
        configure(&settings)
        let result = try ImageConversionService().convert(inputURL: url, settings: settings, outputFolder: outputDirectory)
        return (result.outputURL, result.outputSize)
    }

    private func makeImage(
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

    private func writeFixture(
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

    private func readBack(_ url: URL) throws -> (image: CGImage, properties: [CFString: Any], type: String) {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), "Unreadable output")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), "Undecodable output")
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        return (image, properties, (CGImageSourceGetType(source) as String?) ?? "")
    }

    /// RGBA bytes of one pixel (top-left origin), read in the image's own colour
    /// space so the stored values are returned without any conversion.
    private func samplePixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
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

    private func srgbBytes(of color: CGColor) -> [UInt8] {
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

    private func maxChannelDifference(_ lhs: [UInt8], _ rhs: [UInt8]) -> Int {
        zip(lhs, rhs).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
