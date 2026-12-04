import CoreGraphics
import ImageIO
import XCTest
@testable import WebPConverterMac

final class WatermarkTests: ConversionTestCase {
    private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    /// Dark gray photo, 400×300.
    private lazy var photo = makeImage(width: 400, height: 300, color: [0.2, 0.2, 0.2, 1])
    private let base = 51 // 0.2 × 255

    // MARK: - Text

    func testDisabledWatermarkLeavesTheImageUntouched() throws {
        var watermark = textWatermark()
        watermark.isEnabled = false
        let result = try XCTUnwrap(WatermarkRenderer.apply(watermark, logo: nil, to: photo, in: sRGB))
        XCTAssertTrue(result === photo)
    }

    func testTextLandsInTheChosenCornerOnly() throws {
        let stamped = try XCTUnwrap(WatermarkRenderer.apply(textWatermark(), logo: nil, to: photo, in: sRGB))

        XCTAssertGreaterThan(brightestValue(in: stamped, x: 250..<396, y: 230..<296), base + 100,
                             "White text expected bottom-right")
        XCTAssertEqual(brightestValue(in: stamped, x: 0..<150, y: 0..<100), base, accuracy: 2,
                       "Top-left must stay untouched")
    }

    func testTopLeftPosition() throws {
        var watermark = textWatermark()
        watermark.position = .topLeft
        let stamped = try XCTUnwrap(WatermarkRenderer.apply(watermark, logo: nil, to: photo, in: sRGB))

        XCTAssertGreaterThan(brightestValue(in: stamped, x: 4..<150, y: 4..<70), base + 100)
        XCTAssertEqual(brightestValue(in: stamped, x: 250..<396, y: 230..<296), base, accuracy: 2)
    }

    func testLowerOpacityIsFainter() throws {
        var faint = textWatermark()
        faint.opacity = 0.3
        let strong = try XCTUnwrap(WatermarkRenderer.apply(textWatermark(), logo: nil, to: photo, in: sRGB))
        let weak = try XCTUnwrap(WatermarkRenderer.apply(faint, logo: nil, to: photo, in: sRGB))

        XCTAssertLessThan(brightestValue(in: weak, x: 250..<396, y: 230..<296),
                          brightestValue(in: strong, x: 250..<396, y: 230..<296))
    }

    func testEmptyTextDrawsNothing() throws {
        var watermark = textWatermark()
        watermark.text = "   "
        let stamped = try XCTUnwrap(WatermarkRenderer.apply(watermark, logo: nil, to: photo, in: sRGB))
        XCTAssertEqual(brightestValue(in: stamped, x: 0..<400, y: 0..<300), base, accuracy: 2)
    }

    // MARK: - Logo

    func testLogoIsCenteredAndSizedRelativeToThePhoto() throws {
        let logo = makeImage(width: 50, height: 50, color: [1, 0, 0, 1])
        var watermark = WatermarkSettings()
        watermark.isEnabled = true
        watermark.kind = .logo
        watermark.position = .center
        watermark.opacity = 1
        watermark.relativeSize = 0.2 // 80 px wide on a 400 px photo → x 160..<240

        let stamped = try XCTUnwrap(WatermarkRenderer.apply(watermark, logo: logo, to: photo, in: sRGB))

        let center = samplePixel(stamped, x: 200, y: 150)
        XCTAssertGreaterThan(center[0], 240)
        XCTAssertLessThan(center[1], 20)
        XCTAssertEqual(Int(samplePixel(stamped, x: 162, y: 150)[0]), 255, accuracy: 3, "Inside the 80 px box")
        XCTAssertEqual(Int(samplePixel(stamped, x: 155, y: 150)[0]), base, accuracy: 3, "Outside the 80 px box")
    }

    func testLogoWithoutAFileIsSkipped() throws {
        var watermark = WatermarkSettings()
        watermark.isEnabled = true
        watermark.kind = .logo
        let stamped = try XCTUnwrap(WatermarkRenderer.apply(watermark, logo: nil, to: photo, in: sRGB))
        XCTAssertEqual(brightestValue(in: stamped, x: 0..<400, y: 0..<300), base, accuracy: 2)
    }

    // MARK: - End to end & persistence

    func testConvertedFileCarriesTheWatermark() throws {
        let source = try writeFixture(photo, name: "photo", type: .png)

        let output = try readBack(try convert(source) { $0.watermark = textWatermark() }.url)

        XCTAssertGreaterThan(brightestValue(in: output.image, x: 250..<396, y: 230..<296), base + 80)
    }

    func testWatermarkKeepsTransparency() throws {
        let source = try writeFixture(makeImage(width: 200, height: 100, transparentLeftHalf: true), name: "logo", type: .png)
        var watermark = textWatermark()
        watermark.position = .bottomRight

        let output = try readBack(try convert(source) { $0.watermark = watermark }.url)

        XCTAssertLessThan(samplePixel(output.image, x: 10, y: 10)[3], 10, "Transparent area stays transparent")
    }

    @MainActor
    func testWatermarkSettingsSurviveARelaunch() {
        let defaults = UserDefaults(suiteName: "OrloTests-\(UUID().uuidString)")!
        let store = ConversionPresetStore(userDefaults: defaults)
        var watermark = textWatermark()
        watermark.text = "© Studio Nodoo"
        watermark.position = .bottomLeft

        ConversionViewModel(presetStore: store, userDefaults: defaults).updateWatermark(watermark)
        let relaunched = ConversionViewModel(presetStore: store, userDefaults: defaults)

        XCTAssertEqual(relaunched.settings.watermark, watermark)
    }

    func testPartialSavedSettingsDecodeWithDefaults() throws {
        let decoded = try JSONDecoder().decode(WatermarkSettings.self, from: Data(#"{"isEnabled":true,"text":"© Moi"}"#.utf8))
        XCTAssertTrue(decoded.isEnabled)
        XCTAssertEqual(decoded.text, "© Moi")
        XCTAssertEqual(decoded.position, .bottomRight)
    }

    // MARK: - Helpers

    private func textWatermark() -> WatermarkSettings {
        var watermark = WatermarkSettings()
        watermark.isEnabled = true
        watermark.kind = .text
        watermark.text = "© Jane Doe"
        watermark.opacity = 0.9
        watermark.relativeSize = 0.3
        return watermark
    }

    /// Highest red value in a region (top-left origin), sampled every 2 px.
    private func brightestValue(in image: CGImage, x: Range<Int>, y: Range<Int>) -> Int {
        var brightest = 0
        for row in stride(from: y.lowerBound, to: y.upperBound, by: 2) {
            for column in stride(from: x.lowerBound, to: x.upperBound, by: 2) {
                brightest = max(brightest, Int(samplePixel(image, x: column, y: row)[0]))
            }
        }
        return brightest
    }
}
