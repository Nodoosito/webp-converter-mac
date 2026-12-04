import CoreGraphics
import ImageIO
import XCTest
@testable import WebPConverterMac

final class SharpeningTests: ConversionTestCase {
    private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    func testNoSharpeningLeavesTheImageUntouched() throws {
        let edge = makeStepEdge()
        let result = try XCTUnwrap(Sharpener.sharpen(edge, level: .none, in: sRGB))
        XCTAssertTrue(result === edge)
    }

    func testSharpeningAddsContrastAcrossAnEdge() throws {
        let edge = makeStepEdge() // dark 77 | light 179, edge between x=19 and x=20
        let sharpened = try XCTUnwrap(Sharpener.sharpen(edge, level: .strong, in: sRGB))

        XCTAssertLessThan(Int(samplePixel(sharpened, x: 19, y: 4)[0]), 77 - 3, "Dark side gets darker at the edge")
        XCTAssertGreaterThan(Int(samplePixel(sharpened, x: 20, y: 4)[0]), 179 + 3, "Light side gets lighter at the edge")
        XCTAssertEqual(Int(samplePixel(sharpened, x: 2, y: 4)[0]), 77, accuracy: 1, "Flat areas stay flat")
    }

    func testStrongerLevelsSharpenMore() throws {
        let edge = makeStepEdge()
        let overshoots = try [SharpeningLevel.light, .standard, .strong].map { level -> Int in
            let image = try XCTUnwrap(Sharpener.sharpen(edge, level: level, in: sRGB))
            return Int(samplePixel(image, x: 20, y: 4)[0]) - 179
        }
        XCTAssertEqual(overshoots, overshoots.sorted())
        XCTAssertLessThan(overshoots[0], overshoots[2])
    }

    func testSharpeningKeepsTransparency() throws {
        let source = try writeFixture(makeImage(width: 200, height: 100, transparentLeftHalf: true), name: "logo", type: .png)

        let output = try readBack(try convert(source) { $0.sharpening = .strong }.url)

        XCTAssertLessThan(samplePixel(output.image, x: 20, y: 50)[3], 10)
        XCTAssertGreaterThan(samplePixel(output.image, x: 180, y: 50)[3], 245)
    }

    func testSharpeningKeepsTheChosenColorProfile() throws {
        let p3 = try XCTUnwrap(CGColorSpace(name: CGColorSpace.displayP3))
        let source = try writeFixture(makeImage(width: 64, height: 64, space: p3), name: "p3", type: .png)

        let output = try readBack(try convert(source) {
            $0.sharpening = .standard
            $0.colorProfile = .displayP3
        }.url)

        let profile = output.properties[kCGImagePropertyProfileName] as? String
        XCTAssertTrue(profile?.contains("P3") == true, "Got \(profile ?? "no profile")")
    }

    // MARK: - Helpers

    private func makeStepEdge() -> CGImage {
        let context = CGContext(
            data: nil, width: 40, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        context.setFillColor(red: 77 / 255, green: 77 / 255, blue: 77 / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 20, height: 8))
        context.setFillColor(red: 179 / 255, green: 179 / 255, blue: 179 / 255, alpha: 1)
        context.fill(CGRect(x: 20, y: 0, width: 20, height: 8))
        return context.makeImage()!
    }
}
