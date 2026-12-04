import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WebPConverterMac

final class ResizeTests: XCTestCase {

    // MARK: - Long edge

    func testLongEdgeScalesLandscapeByItsWidth() {
        XCTAssertEqual(longEdge(2048).targetSize(for: CGSize(width: 4000, height: 3000)),
                       CGSize(width: 2048, height: 1536))
    }

    func testLongEdgeScalesPortraitByItsHeight() {
        XCTAssertEqual(longEdge(2048).targetSize(for: CGSize(width: 3000, height: 4000)),
                       CGSize(width: 1536, height: 2048))
    }

    func testLongEdgeNeverEnlargesSmallPhotos() {
        XCTAssertEqual(longEdge(2048).targetSize(for: CGSize(width: 1000, height: 800)),
                       CGSize(width: 1000, height: 800))
    }

    func testLongEdgeAppliesToTheUprightImage() throws {
        // Stored 400×200 with "rotate 90°" → upright 200×400 → long edge 100 → 50×100.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("OrloResize-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let source = folder.appendingPathComponent("portrait.jpg")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(source as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, makeImage(width: 400, height: 200),
                                   [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        var settings = ConversionSettings()
        settings.resizeSettings = longEdge(100)
        let result = try ImageConversionService().convert(inputURL: source, settings: settings, outputFolder: folder)

        let size = try XCTUnwrap(ConversionViewModel.orientedPixelSize(of: result.outputURL))
        XCTAssertEqual(size, CGSize(width: 50, height: 100))
    }

    // MARK: - Backward compatibility

    func testPresetsSavedBeforeLongEdgeStillLoad() throws {
        let legacy = #"{"mode":"Largeur","percentage":100,"width":150,"height":150,"keepAspectRatio":true}"#
        let decoded = try JSONDecoder().decode(ResizeSettings.self, from: Data(legacy.utf8))

        XCTAssertEqual(decoded.mode, .width)
        XCTAssertEqual(decoded.width, 150)
        XCTAssertEqual(decoded.longEdge, 2048, "Missing field falls back to the default")
    }

    // MARK: - Helpers

    private func longEdge(_ pixels: Double) -> ResizeSettings {
        var settings = ResizeSettings()
        settings.mode = .longEdge
        settings.longEdge = pixels
        return settings
    }

    private func makeImage(width: Int, height: Int) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        context.setFillColor(red: 0.3, green: 0.5, blue: 0.7, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }
}
