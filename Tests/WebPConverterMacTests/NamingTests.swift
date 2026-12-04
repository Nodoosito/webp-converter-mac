import ImageIO
import XCTest
@testable import WebPConverterMac

final class NamingTests: ConversionTestCase {
    private let context = OutputNamer.Context(
        originalName: "IMG_1234",
        presetName: "Portfolio Été",
        width: 2048,
        height: 1365,
        captureDate: OutputNamer.captureDate(fromEXIF: "2026:05:01 10:00:00"),
        quality: 0.82,
        sequenceNumber: 7,
        batchSize: 120
    )

    // MARK: - Tokens

    func testFrenchAndEnglishTokensExpand() {
        XCTAssertEqual(OutputNamer.expand("{nom}-{largeur}x{hauteur}", context: context), "IMG_1234-2048x1365")
        XCTAssertEqual(OutputNamer.expand("{name}-{width}x{height}", context: context), "IMG_1234-2048x1365")
        XCTAssertEqual(OutputNamer.expand("{date}_{n}", context: context), "2026-05-01_007")
        XCTAssertEqual(OutputNamer.expand("{dimensions}-q{qualite}", context: context), "2048x1365-q82")
    }

    func testTokensAreCaseInsensitive() {
        XCTAssertEqual(OutputNamer.expand("{NOM}{Date}", context: context), "IMG_12342026-05-01")
    }

    func testPresetTokenIsAWebFriendlySlug() {
        XCTAssertEqual(OutputNamer.expand("{preset}", context: context), "portfolio-ete")
    }

    func testUnknownTokensStayVisible() {
        XCTAssertEqual(OutputNamer.expand("{nom}-{typo}", context: context), "IMG_1234-{typo}")
    }

    func testSequenceNumberIsPaddedToTheBatchSize() {
        var big = context
        big.batchSize = 2500
        big.sequenceNumber = 42
        XCTAssertEqual(OutputNamer.expand("{n}", context: big), "0042")
    }

    // MARK: - Modes & safety

    func testBuiltInModes() {
        XCTAssertEqual(OutputNamer.baseName(mode: .none, pattern: "", context: context), "IMG_1234")
        XCTAssertEqual(OutputNamer.baseName(mode: .dimensions, pattern: "", context: context), "IMG_1234-2048x1365")
        XCTAssertEqual(OutputNamer.baseName(mode: .presetName, pattern: "", context: context), "IMG_1234-portfolio-ete")
    }

    func testCustomNamesAreSafeFileNames() {
        XCTAssertEqual(OutputNamer.baseName(mode: .custom, pattern: "../{nom}/x:y", context: context), "-IMG_1234-x-y")
        XCTAssertEqual(OutputNamer.baseName(mode: .custom, pattern: ".hidden", context: context), "hidden")
    }

    func testEmptyCustomPatternFallsBackToTheOriginalName() {
        XCTAssertEqual(OutputNamer.baseName(mode: .custom, pattern: "   ", context: context), "IMG_1234")
    }

    // MARK: - End to end

    func testCustomPatternUsesCaptureDateAndBatchNumber() throws {
        let source = try writeFixture(
            makeImage(width: 64, height: 48), name: "IMG_0001", type: .jpeg,
            properties: [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:05:01 10:00:00"]]
        )
        var settings = ConversionSettings()
        settings.suffixMode = .custom
        settings.namingPattern = "mariage_{date}_{n}"

        let result = try ImageConversionService().convert(
            inputURL: source, settings: settings, outputFolder: outputDirectory,
            sequenceNumber: 12, batchSize: 40
        )

        XCTAssertEqual(result.outputURL.lastPathComponent, "mariage_2026-05-01_012.webp")
    }

    func testPresetsSavedBeforeCustomNamingGetTheDefaultPattern() throws {
        let json = #"{"id":"\#(UUID().uuidString)","name":"Ancien","quality":0.8,"resizeSettings":{"mode":"Taille originale"}}"#
        let preset = try JSONDecoder().decode(ConversionPreset.self, from: Data(json.utf8))
        XCTAssertEqual(preset.namingPattern, ConversionSettings.defaultNamingPattern)
    }
}
