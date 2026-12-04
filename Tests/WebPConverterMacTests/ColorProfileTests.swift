import CoreGraphics
import ImageIO
import XCTest
@testable import WebPConverterMac

final class ColorProfileTests: ConversionTestCase {
    private let p3Color: [CGFloat] = [0.9, 0.3, 0.1, 1]

    func testSRGBOutputIsUntagged() throws {
        let source = try writeFixture(makeImage(width: 64, height: 64), name: "photo", type: .png)

        let output = try readBack(try convert(source) { $0.colorProfile = .sRGB }.url)

        XCTAssertNil(output.properties[kCGImagePropertyProfileName],
                     "sRGB is the web default: no ICC profile, smallest file")
    }

    func testDisplayP3OutputEmbedsItsProfileAndKeepsWideGamutValues() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let source = try writeFixture(makeImage(width: 64, height: 64, space: p3, color: p3Color), name: "p3", type: .png)

        let output = try readBack(try convert(source) { $0.colorProfile = .displayP3 }.url)

        let profile = try XCTUnwrap(output.properties[kCGImagePropertyProfileName] as? String, "ICC profile missing")
        XCTAssertTrue(profile.contains("P3"), "Got profile \(profile)")
        // Stored in P3, so the original P3 component values survive (not clipped to sRGB).
        let pixel = samplePixel(output.image, x: 32, y: 32)
        let p3Bytes = p3Color.prefix(3).map { UInt8(($0 * 255).rounded()) }
        XCTAssertLessThanOrEqual(maxChannelDifference(Array(pixel.prefix(3)), p3Bytes), 8)
    }

    func testOriginalProfileKeepsAdobeRGB() throws {
        let adobe = try XCTUnwrap(CGColorSpace(name: CGColorSpace.adobeRGB1998))
        let source = try writeFixture(makeImage(width: 64, height: 64, space: adobe), name: "adobe", type: .tiff)

        let output = try readBack(try convert(source) { $0.colorProfile = .original }.url)

        let profile = try XCTUnwrap(output.properties[kCGImagePropertyProfileName] as? String, "ICC profile missing")
        XCTAssertTrue(profile.localizedCaseInsensitiveContains("Adobe RGB"), "Got profile \(profile)")
    }

    func testOriginalProfileOfAnSRGBPhotoStaysUntagged() throws {
        let source = try writeFixture(makeImage(width: 64, height: 64), name: "srgb", type: .png)

        let output = try readBack(try convert(source) { $0.colorProfile = .original }.url)

        XCTAssertNil(output.properties[kCGImagePropertyProfileName])
    }

    // MARK: - Presets

    func testPresetRoundTripKeepsColorProfile() throws {
        var settings = ConversionSettings()
        settings.colorProfile = .displayP3
        let preset = ConversionPreset(name: "P3", settings: settings)

        let decoded = try JSONDecoder().decode(ConversionPreset.self, from: JSONEncoder().encode(preset))

        XCTAssertEqual(decoded.colorProfile, .displayP3)
        XCTAssertTrue(decoded.matches(settings))
    }

    func testPresetsSavedBeforeColorProfilesDefaultToSRGB() throws {
        let legacy = """
        {"id":"\(UUID().uuidString)","name":"Ancien","quality":0.8,
         "resizeSettings":{"mode":"Taille originale","percentage":100,"width":1920,"height":1080,"keepAspectRatio":true},
         "removeMetadata":true,"suffixMode":"Aucun","isSystemPreset":false}
        """
        let decoded = try JSONDecoder().decode(ConversionPreset.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.colorProfile, .sRGB)
    }

    func testPresetMatchingIgnoresValuesTheResizeModeDoesNotUse() {
        let preset = ConversionPreset(name: "Original", settings: ConversionSettings())
        var settings = ConversionSettings()
        settings.resizeSettings.width = 500 // typed earlier, but the mode is still "original"

        XCTAssertTrue(preset.matches(settings))
    }
}
