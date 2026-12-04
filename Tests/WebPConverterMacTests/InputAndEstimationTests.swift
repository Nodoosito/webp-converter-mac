import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WebPConverterMac

final class InputAndEstimationTests: XCTestCase {

    // MARK: - Accepted inputs

    func testCameraRAWAndTIFFAreAccepted() {
        let service = FileService()
        for name in ["a.CR3", "a.cr2", "a.NEF", "a.arw", "a.RAF", "a.orf", "a.rw2", "a.dng", "a.pef",
                     "a.tif", "a.tiff", "a.jpg", "a.JPEG", "a.png", "a.heic", "a.heif"] {
            XCTAssertTrue(service.isSupportedImage(url: URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
    }

    func testNonImageAndOutputFormatsAreRejected() {
        let service = FileService()
        for name in ["a.pdf", "a.txt", "a.mov", "a.webp", "noextension"] {
            XCTAssertFalse(service.isSupportedImage(url: URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
    }

    // MARK: - Size estimate

    func testEstimationCurveIsMonotonic() {
        let samples = stride(from: 0.1, through: 1.0, by: 0.05).map(ConversionViewModel.estimatedBytesPerPixel)
        XCTAssertEqual(samples, samples.sorted(), "Higher quality can never be estimated smaller")
    }

    @MainActor
    func testEstimateIsBasedOnOutputPixelsNotFileSize() throws {
        let viewModel = makeViewModel()
        viewModel.updateQuality(0.8)
        viewModel.updateResizeMode(.width)
        viewModel.updateWidth(1500)

        // A 45 MB RAW of 6000×4000 resized to 1500×1000.
        var item = FileConversionItem(inputURL: URL(fileURLWithPath: "/tmp/a.cr3"), inputSize: 45_000_000)
        item.pixelSize = CGSize(width: 6000, height: 4000)

        let estimate = try XCTUnwrap(viewModel.estimatedOutputSize(for: item))
        let expected = 1500.0 * 1000.0 * ConversionViewModel.estimatedBytesPerPixel(quality: 0.8)
        XCTAssertEqual(Double(estimate), expected, accuracy: 1)
        XCTAssertLessThan(estimate, 1_000_000, "Must not scale with the 45 MB source file")
    }

    @MainActor
    func testEstimateWaitsForPixelSize() {
        let viewModel = makeViewModel()
        let item = FileConversionItem(inputURL: URL(fileURLWithPath: "/tmp/a.jpg"), inputSize: 1_000_000)

        XCTAssertNil(viewModel.estimatedOutputSize(for: item))
        XCTAssertEqual(viewModel.displayEstimatedSize(for: item), "…")
    }

    /// Calibration aid, skipped by default. Point ORLO_SAMPLE_PHOTOS at a folder
    /// of real photos (RAW, JPEG, TIFF…) to compare measured bytes per pixel
    /// with `ConversionViewModel.estimationCurve`:
    ///
    ///     ORLO_SAMPLE_PHOTOS=~/Pictures/samples swift test --filter Calibration
    func testCalibrationAgainstSamplePhotos() throws {
        guard let path = ProcessInfo.processInfo.environment["ORLO_SAMPLE_PHOTOS"] else {
            throw XCTSkip("Set ORLO_SAMPLE_PHOTOS to a folder of photos to calibrate the size estimate")
        }
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        let photos = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { FileService().isSupportedImage(url: $0) }
        try XCTSkipIf(photos.isEmpty, "No supported photo in \(folder.path)")

        let output = FileManager.default.temporaryDirectory.appendingPathComponent("OrloCalibration-\(UUID())")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: output) }

        for quality in ConversionViewModel.estimationCurve.map(\.quality) {
            var measured: [Double] = []
            for photo in photos {
                var settings = ConversionSettings()
                settings.quality = quality
                settings.resizeSettings.mode = .width
                settings.resizeSettings.width = 2048
                let result = try ImageConversionService().convert(inputURL: photo, settings: settings, outputFolder: output)
                let size = try XCTUnwrap(ConversionViewModel.orientedPixelSize(of: result.outputURL))
                measured.append(Double(result.outputSize) / Double(size.width * size.height))
            }
            let median = measured.sorted()[measured.count / 2]
            let curve = ConversionViewModel.estimatedBytesPerPixel(quality: quality)
            print(String(format: "[calibration] q=%.2f  médiane mesurée=%.3f o/px  courbe=%.3f o/px  (%d photos)",
                         quality, median, curve, measured.count))
        }
    }

    // MARK: - Helpers

    @MainActor
    private func makeViewModel() -> ConversionViewModel {
        let defaults = UserDefaults(suiteName: "OrloTests-\(UUID().uuidString)")!
        return ConversionViewModel(presetStore: ConversionPresetStore(userDefaults: defaults), userDefaults: defaults)
    }
}

final class GainFormattingTests: XCTestCase {
    func testGainsAreAlwaysSigned() {
        XCTAssertTrue(ConversionViewModel.signedPercent(-28).hasPrefix("\u{2212}"), "Saving uses a real minus sign")
        XCTAssertTrue(ConversionViewModel.signedPercent(44).hasPrefix("+"), "An increase must never read as a saving")
        XCTAssertFalse(ConversionViewModel.signedPercent(0).hasPrefix("+"))
    }
}
