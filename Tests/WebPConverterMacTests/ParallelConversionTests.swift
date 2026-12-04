import Foundation
import XCTest
@testable import WebPConverterMac

final class ParallelConversionTests: ConversionTestCase {

    func testReserverHandsOutUniqueNamesUnderConcurrency() {
        let reserver = OutputNameReserver()
        let folder = outputDirectory!
        let lock = NSLock()
        var names: [String] = []

        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            let url = reserver.reserveURL(forBaseName: "photo", in: folder, pathExtension: "webp")
            lock.lock(); names.append(url.lastPathComponent); lock.unlock()
        }

        XCTAssertEqual(names.count, 200)
        XCTAssertEqual(Set(names).count, 200, "Two conversions must never share an output name")
    }

    @MainActor
    func testBatchConvertsEverythingInParallelWithoutNameClashes() async throws {
        // Six different photos all called "photo.jpg", from six folders, plus two others.
        var sources: [URL] = []
        for index in 0..<6 {
            let folder = workDirectory.appendingPathComponent("shoot\(index)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("photo.jpg")
            try FileManager.default.moveItem(at: try writeFixture(makeImage(width: 300, height: 200), name: "tmp\(index)", type: .jpeg), to: url)
            sources.append(url)
        }
        sources.append(try writeFixture(makeImage(width: 300, height: 200), name: "portrait", type: .png))
        sources.append(try writeFixture(makeImage(width: 300, height: 200), name: "paysage", type: .tiff))

        let viewModel = makeViewModel()
        viewModel.settings.outputFolder = outputDirectory
        viewModel.addFiles(sources)
        viewModel.convertAll()
        try await waitUntilIdle(viewModel)

        XCTAssertEqual(viewModel.processedCount, 8)
        for item in viewModel.items {
            guard case .success = item.status else {
                return XCTFail("\(item.filename) did not convert: \(item.status)")
            }
        }
        let outputs = try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path)
        XCTAssertEqual(outputs.filter { $0.hasPrefix("photo") }.count, 6, "Six distinct photo*.webp files")
        XCTAssertEqual(outputs.count, 8)
        XCTAssertEqual(viewModel.progress, 1, accuracy: 0.0001)
    }

    @MainActor
    func testCancelBeforeStartLeavesFilesPending() async throws {
        let sources = try (0..<10).map {
            try writeFixture(makeImage(width: 200, height: 200), name: "img\($0)", type: .jpeg)
        }
        let viewModel = makeViewModel()
        viewModel.settings.outputFolder = outputDirectory
        viewModel.addFiles(sources)

        viewModel.convertAll()
        viewModel.stopConversion()
        try await waitUntilIdle(viewModel)

        XCTAssertFalse(viewModel.isConverting)
        XCTAssertTrue(viewModel.items.allSatisfy { $0.status == .pending }, "Nothing starts after a cancel")
        XCTAssertNotNil(viewModel.globalError, "The user is told the processing stopped")
    }

    func testConcurrencyIsBounded() {
        XCTAssertGreaterThanOrEqual(ConversionViewModel.maxConcurrentConversions, 1)
        XCTAssertLessThanOrEqual(ConversionViewModel.maxConcurrentConversions, 4)
    }

    // MARK: - Helpers

    @MainActor
    private func makeViewModel() -> ConversionViewModel {
        let defaults = UserDefaults(suiteName: "OrloTests-\(UUID().uuidString)")!
        return ConversionViewModel(presetStore: ConversionPresetStore(userDefaults: defaults), userDefaults: defaults)
    }

    @MainActor
    private func waitUntilIdle(_ viewModel: ConversionViewModel, timeout: TimeInterval = 30) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while viewModel.isConverting {
            if Date() > deadline { return XCTFail("Batch did not finish in \(timeout) s") }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}
