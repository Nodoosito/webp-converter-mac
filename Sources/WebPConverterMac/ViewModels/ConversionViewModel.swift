import AppKit
import Foundation
import ImageIO

@MainActor
final class ConversionViewModel: ObservableObject {
    struct PreviewInfo {
        let image: NSImage?
        let fileSize: Int64
        let dimensions: CGSize?
    }

    /// One file of a batch, as handed to the parallel conversion.
    private struct ConversionJob: Sendable {
        let id: UUID
        let url: URL
        let sequenceNumber: Int

        struct Outcome: Sendable {
            let id: UUID
            let result: Result<(outputURL: URL, outputSize: Int64), Error>
        }
    }

    private struct LoadedPreview {
        let image: NSImage?
        let dimensions: CGSize?
    }

    private enum PreviewMessageState {
        case selectFile
        case loading
        case availableAfterConversion
        case none

        var localizedText: String {
            switch self {
            case .selectFile:
                return L10n.text("vm.preview.select_file")
            case .loading:
                return L10n.text("vm.preview.loading")
            case .availableAfterConversion:
                return L10n.text("vm.preview.available_after_conversion")
            case .none:
                return ""
            }
        }
    }

    private enum GlobalErrorDescriptor {
        case emptyPresetName
        case protectedPresetName
        case missingOutputFolder
        case processingStopped
        case custom(String)

        var localizedText: String {
            switch self {
            case .emptyPresetName:
                return L10n.text("vm.error.preset.empty")
            case .protectedPresetName:
                return L10n.text("vm.error.preset.protected")
            case .missingOutputFolder:
                return L10n.text("vm.error.output_folder.missing")
            case .processingStopped:
                return L10n.text("vm.error.processing_stopped")
            case .custom(let value):
                return value
            }
        }
    }

    private let percentageRange: ClosedRange<Double> = 1...100
    private let dimensionRange: ClosedRange<Double> = 1...20_000
    private let outputFolderBookmarkKey = "outputFolderBookmark"
    private let watermarkDefaultsKey = "watermarkSettings"
    private var securityScopedFolder: URL?

    @Published private(set) var items: [FileConversionItem] = []
    @Published var settings = ConversionSettings()
    @Published private var globalErrorDescriptor: GlobalErrorDescriptor?
    @Published private(set) var isConverting = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var presets: [ConversionPreset] = []
    @Published var selectedPresetID: UUID?

    /// Sort order of the queue table (empty: insertion order).
    @Published var sortOrder: [KeyPathComparator<FileConversionItem>] = []
    @Published var selectedItemID: UUID?

    @Published private(set) var originalPreview: PreviewInfo?
    @Published private(set) var convertedPreview: PreviewInfo?
    @Published private var previewState: PreviewMessageState = .selectFile

    private let fileService = FileService()
    private let conversionService = ImageConversionService()
    private let presetStore: ConversionPresetStore
    private let userDefaults: UserDefaults
    private var conversionTask: Task<Void, Never>?

    var globalError: String? {
        globalErrorDescriptor?.localizedText
    }

    var previewMessage: String {
        previewState.localizedText
    }

    var canConvert: Bool { !items.isEmpty && settings.outputFolder != nil && !isConverting }
    var totalCount: Int { items.count }
    var processedCount: Int {
        items.filter { item in
            switch item.status {
            case .success, .failure: return true
            case .pending, .processing: return false
            }
        }.count
    }
    var totalGainInMegabytes: Double {
        let successfulItems = items.compactMap { item -> (inputSize: Int64, outputSize: Int64)? in
            guard case .success(_, let outputSize) = item.status else { return nil }
            return (item.inputSize, outputSize)
        }

        let totalInputSize = successfulItems.reduce(Int64(0)) { $0 + $1.inputSize }
        let totalOutputSize = successfulItems.reduce(Int64(0)) { $0 + $1.outputSize }
        return Double(totalInputSize - totalOutputSize) / 1_048_576
    }

    var formattedTotalGain: String {
        let formatter = NumberFormatter()
        formatter.locale = AppLanguage.current.locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let formattedValue = formatter.string(from: NSNumber(value: totalGainInMegabytes)) ?? "0.00"
        return L10n.format("vm.total_gain.megabytes", formattedValue)
    }

    var selectedPreset: ConversionPreset? {
        guard let selectedPresetID else { return nil }
        return presets.first(where: { $0.id == selectedPresetID })
    }

    var canDeleteSelectedPreset: Bool { selectedPreset?.isSystemPreset == false }

    init(
        presetStore: ConversionPresetStore = ConversionPresetStore(),
        userDefaults: UserDefaults = .standard
    ) {
        self.presetStore = presetStore
        self.userDefaults = userDefaults
        presets = presetStore.loadPresets()
        settings.outputFolder = restoredOutputFolder()
        settings.watermark = restoredWatermark()
        selectedPresetID = matchingPresetID(for: settings)
        #if DEBUG
        loadDemoContentIfRequested()
        #endif
    }

    #if DEBUG
    /// Development only: ORLO_DEMO_FOLDER preloads the queue and ORLO_DEMO_OUTPUT
    /// sets the output folder (not persisted), so the interface can be reviewed
    /// and captured reproducibly. Compiled out of Release builds.
    private func loadDemoContentIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        if let output = environment["ORLO_DEMO_OUTPUT"] {
            settings.outputFolder = URL(fileURLWithPath: output, isDirectory: true)
        }
        guard let folder = environment["ORLO_DEMO_FOLDER"],
              let urls = try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: folder, isDirectory: true),
                includingPropertiesForKeys: nil
              ) else {
            return
        }
        addFiles(urls.sorted { $0.lastPathComponent < $1.lastPathComponent })

        // In-memory only (never persisted), to stage a web or photographer setup.
        switch environment["ORLO_DEMO_PROFILE"] {
        case "web":
            settings.quality = 0.8
            settings.resizeSettings.mode = .width
            settings.resizeSettings.width = 1920
            settings.resizeSettings.keepAspectRatio = true
            settings.colorProfile = .sRGB
            settings.metadataPolicy = .none
            settings.sharpening = .none
            settings.suffixMode = .dimensions
            refreshSelectedPreset()
        case "hero", "photographer":
            settings.quality = 0.82
            settings.resizeSettings.mode = .longEdge
            settings.resizeSettings.longEdge = 2048
            settings.metadataPolicy = .copyrightOnly
            settings.sharpening = .light
            if environment["ORLO_DEMO_PROFILE"] == "photographer" {
                settings.watermark.isEnabled = true
                settings.watermark.kind = .text
                settings.watermark.text = "© Nodoo Studio"
                settings.watermark.position = .bottomRight
                settings.watermark.opacity = 0.85
                settings.watermark.relativeSize = 0.24
            }
            refreshSelectedPreset()
        default:
            break
        }

        if let match = environment["ORLO_DEMO_SELECT"],
           let item = items.first(where: { $0.filename.localizedCaseInsensitiveContains(match) }) {
            updateSelectedItem(id: item.id)
        } else if environment["ORLO_DEMO_SELECT_FIRST"] != nil {
            updateSelectedItem(id: items.first?.id)
        }
        if environment["ORLO_DEMO_AUTOCONVERT"] != nil, settings.outputFolder != nil {
            convertAll()
        }
    }
    #endif

    /// Queue in the order shown by the table — also the order of the {n} token.
    var sortedItems: [FileConversionItem] {
        sortOrder.isEmpty ? items : items.sorted(using: sortOrder)
    }

    var selectedItem: FileConversionItem? {
        guard let selectedItemID else { return nil }
        return items.first(where: { $0.id == selectedItemID })
    }

    func displayName(for preset: ConversionPreset) -> String {
        preset.localizedDisplayName
    }

    func addFilesFromPanel() {
        addFiles(fileService.openImagePanel())
    }

    func addFiles(_ urls: [URL]) {
        globalErrorDescriptor = nil
        let existing = Set(items.map { $0.inputURL.standardizedFileURL })
        let newItems = urls
            .filter { fileService.isSupportedImage(url: $0) }
            .filter { !existing.contains($0.standardizedFileURL) }
            .map { FileConversionItem(inputURL: $0, inputSize: fileService.fileSize(for: $0)) }

        items.append(contentsOf: newItems)
        loadPixelSizes(for: newItems)
        refreshPreviewIfNeeded()
    }

    /// Reads pixel sizes from the file headers off the main thread (no pixel
    /// decoding); the size estimate shows "…" until they arrive.
    private func loadPixelSizes(for newItems: [FileConversionItem]) {
        let requests = newItems.map { ($0.id, $0.inputURL) }
        guard !requests.isEmpty else { return }

        Task {
            let sizes = await Task.detached(priority: .utility) {
                Dictionary(uniqueKeysWithValues: requests.compactMap { id, url in
                    Self.orientedPixelSize(of: url).map { (id, $0) }
                })
            }.value

            var updated = items
            for index in updated.indices {
                if let size = sizes[updated[index].id] {
                    updated[index].pixelSize = size
                }
            }
            items = updated
        }
    }

    nonisolated static func orientedPixelSize(of url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        return ImageConversionService.orientedPixelSize(from: properties)
    }

    func removeItem(_ item: FileConversionItem) {
        items.removeAll { $0.id == item.id }
        if selectedItemID == item.id {
            selectedItemID = nil
            clearPreviewState(.selectFile)
        }
    }

    func removeItems(ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        if let selectedItemID, ids.contains(selectedItemID) {
            self.selectedItemID = nil
            clearPreviewState(.selectFile)
        }
    }

    /// Shows the converted file in the Finder (the source while not converted yet).
    func revealInFinder(_ item: FileConversionItem) {
        if case .success(let outputURL, _) = item.status {
            NSWorkspace.shared.activateFileViewerSelecting([outputURL])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([item.inputURL])
        }
    }

    func openOutputFolder() {
        guard let folder = settings.outputFolder else { return }
        NSWorkspace.shared.open(folder)
    }

    var totalInputSize: Int64 {
        items.reduce(0) { $0 + $1.inputSize }
    }

    /// Expected output weight of the whole queue: real sizes for converted
    /// files, estimates for the others (unknown ones are skipped).
    var expectedTotalOutputSize: Int64 {
        items.reduce(0) { total, item in
            if case .success(_, let outputSize) = item.status { return total + outputSize }
            return total + (estimatedOutputSize(for: item) ?? 0)
        }
    }

    func clearAll() {
        stopConversion()
        items.removeAll()
        progress = 0
        globalErrorDescriptor = nil
        selectedItemID = nil
        clearPreviewState(.selectFile)
    }

    func selectOutputFolder() {
        guard let outputFolder = fileService.openOutputFolderPanel() else { return }
        setOutputFolder(outputFolder, persist: true)
    }

    /// Activates security-scoped access for `url`, releasing any previous folder,
    /// and optionally persists a security-scoped bookmark so access survives
    /// relaunches inside the App Store sandbox.
    private func setOutputFolder(_ url: URL, persist: Bool) {
        if let previous = securityScopedFolder, previous != url {
            previous.stopAccessingSecurityScopedResource()
        }
        securityScopedFolder = url.startAccessingSecurityScopedResource() ? url : nil
        settings.outputFolder = url
        if persist { persistOutputFolder(url) }
    }

    func stopConversion() {
        conversionTask?.cancel()
    }

    func handleDrop(providers: [NSItemProvider]) {
        Task {
            let urls = await fileService.acceptedImageURLs(from: providers)
            addFiles(urls)
        }
    }

    func updateResizeMode(_ mode: ResizeMode) {
        var updated = settings
        updated.resizeSettings.mode = mode
        if mode == .percentage { updated.resizeSettings.keepAspectRatio = true }
        settings = updated
        refreshSelectedPreset()
    }

    func updateQuality(_ quality: Double) {
        var updated = settings
        updated.quality = quality
        settings = updated
        refreshSelectedPreset()
    }

    func updatePercentage(_ percentage: Double) {
        var updated = settings
        updated.resizeSettings.percentage = min(max(percentageRange.lowerBound, percentage), percentageRange.upperBound)
        settings = updated
        refreshSelectedPreset()
    }

    func updateWidth(_ width: Double) {
        var updated = settings
        updated.resizeSettings.width = min(max(dimensionRange.lowerBound, width), dimensionRange.upperBound)
        settings = updated
        refreshSelectedPreset()
    }

    func updateHeight(_ height: Double) {
        var updated = settings
        updated.resizeSettings.height = min(max(dimensionRange.lowerBound, height), dimensionRange.upperBound)
        settings = updated
        refreshSelectedPreset()
    }

    func updateLongEdge(_ longEdge: Double) {
        var updated = settings
        updated.resizeSettings.longEdge = min(max(dimensionRange.lowerBound, longEdge), dimensionRange.upperBound)
        settings = updated
        refreshSelectedPreset()
    }

    func updateKeepAspectRatio(_ keep: Bool) {
        var updated = settings
        updated.resizeSettings.keepAspectRatio = keep
        settings = updated
        refreshSelectedPreset()
    }

    func updateMetadataPolicy(_ policy: MetadataPolicy) {
        var updated = settings
        updated.metadataPolicy = policy
        settings = updated
        refreshSelectedPreset()
    }

    func updateColorProfile(_ colorProfile: ColorProfile) {
        var updated = settings
        updated.colorProfile = colorProfile
        settings = updated
        refreshSelectedPreset()
    }

    func updateSharpening(_ sharpening: SharpeningLevel) {
        var updated = settings
        updated.sharpening = sharpening
        settings = updated
        refreshSelectedPreset()
    }

    func updateNamingPattern(_ pattern: String) {
        var updated = settings
        updated.namingPattern = pattern
        settings = updated
        refreshSelectedPreset()
    }

    /// Live example of the output file name, based on the selected (or first)
    /// file in the queue and its estimated output size.
    var namingExample: String {
        let item = selectedItem ?? sortedItems.first
        let source = item?.pixelSize ?? CGSize(width: 6000, height: 4000)
        let target = settings.resizeSettings.targetSize(for: source)
        let name = OutputNamer.baseName(
            mode: settings.suffixMode,
            pattern: settings.namingPattern,
            context: OutputNamer.Context(
                originalName: item?.inputURL.deletingPathExtension().lastPathComponent ?? "IMG_1234",
                presetName: selectedPreset?.name,
                width: Int(target.width),
                height: Int(target.height),
                captureDate: nil,
                quality: settings.quality,
                sequenceNumber: 1,
                batchSize: max(items.count, 1)
            )
        )
        return name + ".webp"
    }

    func updateWatermark(_ watermark: WatermarkSettings) {
        var updated = settings
        updated.watermark = watermark
        settings = updated
        if let data = try? JSONEncoder().encode(watermark) {
            userDefaults.set(data, forKey: watermarkDefaultsKey)
        }
    }

    /// Lets the user pick a logo and keeps sandbox access to it across launches.
    func chooseWatermarkLogo() {
        guard let url = fileService.openLogoPanel() else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        var watermark = settings.watermark
        watermark.logoBookmark = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        watermark.logoName = url.lastPathComponent
        watermark.kind = .logo
        updateWatermark(watermark)
    }

    /// Decodes the logo once for the whole batch (nil when not needed).
    private func loadWatermarkLogo() -> WatermarkLogo? {
        let watermark = settings.watermark
        guard watermark.isEnabled, watermark.kind == .logo, let bookmark = watermark.logoBookmark else {
            return nil
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        if isStale, let refreshed = try? url.bookmarkData(
            options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil
        ) {
            var updated = watermark
            updated.logoBookmark = refreshed
            updateWatermark(updated)
        }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
            return nil
        }
        return WatermarkLogo(image: image)
    }

    private func restoredWatermark() -> WatermarkSettings {
        guard let data = userDefaults.data(forKey: watermarkDefaultsKey),
              let watermark = try? JSONDecoder().decode(WatermarkSettings.self, from: data) else {
            return WatermarkSettings()
        }
        return watermark
    }

    func updateSuffixMode(_ suffixMode: SuffixMode) {
        var updated = settings
        updated.suffixMode = suffixMode
        settings = updated
        refreshSelectedPreset()
    }

    func applyPreset(id: UUID?) {
        guard let id, let preset = presets.first(where: { $0.id == id }) else {
            selectedPresetID = nil
            return
        }

        var updated = settings
        preset.apply(to: &updated)
        settings = updated
        selectedPresetID = preset.id
    }

    func saveCurrentPreset(named name: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            globalErrorDescriptor = .emptyPresetName
            return
        }
        guard !presetStore.isProtectedPresetName(trimmedName) else {
            globalErrorDescriptor = .protectedPresetName
            return
        }

        globalErrorDescriptor = nil

        let preset = ConversionPreset(name: trimmedName, settings: settings)

        presets.append(preset)
        presetStore.savePresets(presets)
        selectedPresetID = preset.id
    }

    func deletePreset(id: UUID) {
        guard
            let preset = presets.first(where: { $0.id == id }),
            !preset.isSystemPreset,
            !presetStore.isProtectedPresetName(preset.name)
        else {
            return
        }

        presets = presetStore.deletePreset(id: id, from: presets)

        if selectedPresetID == id {
            applyDefaultPreset()
            return
        }

        refreshSelectedPreset()
    }

    func updateSelectedItem(id: UUID?) {
        selectedItemID = id
        refreshPreviewIfNeeded()
    }

    func convertAll() {
        guard let outputFolder = settings.outputFolder else {
            globalErrorDescriptor = .missingOutputFolder
            return
        }

        globalErrorDescriptor = nil
        isConverting = true
        progress = 0
        for index in items.indices { items[index].status = .pending }

        // Numbered in the order shown in the queue, for the {n} token.
        let jobs = sortedItems.enumerated().map { index, item in
            ConversionJob(id: item.id, url: item.inputURL, sequenceNumber: index + 1)
        }
        var settingsSnapshot = settings
        settingsSnapshot.selectedPresetName = selectedPreset?.name
        settingsSnapshot.watermarkLogo = loadWatermarkLogo()
        let snapshot = settingsSnapshot
        let conversionService = self.conversionService
        let reserver = OutputNameReserver()
        let total = jobs.count

        // Runs off the main actor, in parallel, inside the task group.
        let convert: @Sendable (ConversionJob) -> ConversionJob.Outcome = { job in
            let result = Result {
                try conversionService.convert(
                    inputURL: job.url,
                    settings: snapshot,
                    outputFolder: outputFolder,
                    sequenceNumber: job.sequenceNumber,
                    batchSize: total,
                    reserver: reserver
                )
            }
            return ConversionJob.Outcome(id: job.id, result: result)
        }

        conversionTask?.cancel()
        // Keeps macOS from throttling the batch (App Nap) or sleeping while it
        // runs, even when the window is hidden or in the background.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated,
            reason: "Converting images to WebP"
        )

        conversionTask = Task { [weak self] in
            defer { ProcessInfo.processInfo.endActivity(activity) }
            guard let self else { return }
            defer { self.conversionTask = nil }

            var pending = jobs.makeIterator()
            var completed = 0

            await withTaskGroup(of: ConversionJob.Outcome.self) { group in
                // Start up to `maxConcurrentConversions` files…
                for _ in 0..<Self.maxConcurrentConversions {
                    guard !Task.isCancelled, let job = pending.next() else { break }
                    self.updateStatus(.processing, for: job.id)
                    group.addTask(priority: .userInitiated) { convert(job) }
                }

                // …then start the next one each time a file finishes.
                for await outcome in group {
                    switch outcome.result {
                    case .success(let output):
                        self.updateStatus(.success(outputURL: output.outputURL, outputSize: output.outputSize), for: outcome.id)
                    case .failure(let error):
                        self.updateStatus(.failure(message: error.localizedDescription), for: outcome.id)
                    }
                    completed += 1
                    self.progress = Double(completed) / Double(max(total, 1))

                    if !Task.isCancelled, let job = pending.next() {
                        self.updateStatus(.processing, for: job.id)
                        group.addTask(priority: .userInitiated) { convert(job) }
                    }
                }
            }

            if Task.isCancelled {
                // Files already converting finish; files not started stay pending.
                self.finishStoppedConversion()
                return
            }
            self.isConverting = false
        }
    }

    /// Files converted at the same time: half the cores, at most 4 — a
    /// developed RAW can take several hundred MB while it is being processed.
    nonisolated static var maxConcurrentConversions: Int {
        max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
    }

    /// File size in the app's language ("1,5 Mo" / "1.5 MB"), not the system's.
    func formattedSize(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file).locale(AppLanguage.current.locale))
    }

    func formattedGain(for item: FileConversionItem) -> String {
        guard let gain = gainPercentage(for: item) else { return "–" }
        // Rounding −99.7 % to "−100 %" would read as an empty file: keep a decimal there.
        if gain <= -99.5 {
            let formatter = NumberFormatter()
            formatter.locale = AppLanguage.current.locale
            formatter.minimumFractionDigits = 1
            formatter.maximumFractionDigits = 1
            let value = formatter.string(from: NSNumber(value: abs(gain))) ?? String(format: "%.1f", abs(gain))
            return "\u{2212}" + L10n.format("vm.gain.percent_decimal", value)
        }
        return Self.signedPercent(Int(gain.rounded()))
    }

    /// Approximate WebP size from the *output pixel count* and the quality.
    ///
    /// Based on pixels rather than the source file size, which says nothing
    /// for RAW (a 40 MB RAW often yields a 1–2 MB WebP). Real results vary with
    /// image content, so this is a UI hint only — prefixed with "~".
    func estimatedOutputSize(for item: FileConversionItem) -> Int64? {
        guard let pixelSize = item.pixelSize else { return nil }
        let target = settings.resizeSettings.targetSize(for: pixelSize)
        let bytes = Double(target.width * target.height) * Self.estimatedBytesPerPixel(quality: settings.quality)
        return Int64(bytes.rounded())
    }

    /// Bytes per output pixel for photographic content, interpolated from the
    /// median of real photos encoded at 2048 px (landscapes, forest, coast,
    /// city at night, architecture — see `testCalibrationAgainstSamplePhotos`).
    nonisolated static func estimatedBytesPerPixel(quality: Double) -> Double {
        let curve = estimationCurve
        let q = min(max(quality, curve[0].quality), curve[curve.count - 1].quality)
        for (lower, upper) in zip(curve, curve.dropFirst()) where q <= upper.quality {
            let t = (q - lower.quality) / (upper.quality - lower.quality)
            return lower.bytesPerPixel + t * (upper.bytesPerPixel - lower.bytesPerPixel)
        }
        return curve[curve.count - 1].bytesPerPixel
    }

    nonisolated static let estimationCurve: [(quality: Double, bytesPerPixel: Double)] = [
        (0.10, 0.025), (0.50, 0.061), (0.75, 0.080), (0.90, 0.150), (1.00, 0.316)
    ]

    /// "−28 %" / "+12 %": always signed (an increase must never read as a
    /// saving), with a real minus sign as typography wants for numbers.
    nonisolated static func signedPercent(_ value: Int) -> String {
        let magnitude = L10n.format("vm.gain.percent", abs(value))
        switch value {
        case ..<0: return "\u{2212}" + magnitude
        case 1...: return "+" + magnitude
        default: return magnitude
        }
    }

    /// Estimation column text: `~<size>` before conversion, actual size after.
    func displayEstimatedSize(for item: FileConversionItem) -> String {
        if case .success(_, let outputSize) = item.status {
            return formattedSize(outputSize)
        }
        guard let estimate = estimatedOutputSize(for: item) else { return "…" }
        return "≈ " + formattedSize(estimate)
    }

    /// Gain column text: real gain after conversion, `~` estimate before.
    func displayGain(for item: FileConversionItem) -> String {
        if case .success = item.status {
            return formattedGain(for: item)
        }
        guard item.inputSize > 0, let estimated = estimatedOutputSize(for: item) else { return "–" }
        let percent = (Double(estimated - item.inputSize) / Double(item.inputSize)) * 100
        return "≈ " + Self.signedPercent(Int(percent.rounded()))
    }

    private func updateStatus(_ status: FileConversionStatus, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = status
        if id == selectedItemID { refreshPreviewIfNeeded() }
    }

    private func refreshPreviewIfNeeded() {
        guard let item = selectedItem else {
            clearPreviewState(.selectFile)
            return
        }

        let requestedID = item.id
        previewState = .loading

        Task {
            let originalLoaded = await loadPreview(for: item.inputURL)
            let converted = await loadConvertedPreview(for: item)
            guard selectedItemID == requestedID else { return }

            originalPreview = PreviewInfo(image: originalLoaded.image, fileSize: item.inputSize, dimensions: originalLoaded.dimensions)
            convertedPreview = converted
            previewState = converted == nil ? .availableAfterConversion : .none
        }
    }

    private func loadConvertedPreview(for item: FileConversionItem) async -> PreviewInfo? {
        guard case .success(let outputURL, let outputSize) = item.status else { return nil }
        let loaded = await loadPreview(for: outputURL)
        return PreviewInfo(image: loaded.image, fileSize: outputSize, dimensions: loaded.dimensions)
    }

    private func loadPreview(for url: URL) async -> LoadedPreview {
        let decoded = await Task.detached(priority: .userInitiated) {
            Self.decodePreview(of: url)
        }.value
        let image = decoded.image.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        return LoadedPreview(image: image, dimensions: decoded.dimensions)
    }

    /// Upright preview capped at 2048 px, decoded off the main thread so large
    /// photos and RAW files never freeze the interface. RAW files are fully
    /// developed (not their embedded JPEG) so "before" matches what is converted.
    nonisolated private static func decodePreview(of url: URL) -> (image: CGImage?, dimensions: CGSize?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            return (nil, nil)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048
        ]
        return (
            CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            ImageConversionService.orientedPixelSize(from: properties)
        )
    }

    private func clearPreviewState(_ state: PreviewMessageState) {
        previewState = state
        originalPreview = nil
        convertedPreview = nil
    }

    private func persistOutputFolder(_ url: URL) {
        do {
            let data = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            userDefaults.set(data, forKey: outputFolderBookmarkKey)
        } catch {
            userDefaults.removeObject(forKey: outputFolderBookmarkKey)
        }
    }

    private func restoredOutputFolder() -> URL? {
        guard let data = userDefaults.data(forKey: outputFolderBookmarkKey) else {
            return nil
        }

        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            userDefaults.removeObject(forKey: outputFolderBookmarkKey)
            return nil
        }

        securityScopedFolder = url.startAccessingSecurityScopedResource() ? url : nil
        if isStale { persistOutputFolder(url) }
        return url
    }

    private func finishStoppedConversion() {
        isConverting = false
        globalErrorDescriptor = .processingStopped
    }

    private var defaultPresetID: UUID? {
        presets.first(where: { $0.name == ConversionPresetStore.defaultPresetName })?.id
    }

    private func applyDefaultPreset() {
        applyPreset(id: defaultPresetID)
    }

    private func refreshSelectedPreset() {
        selectedPresetID = matchingPresetID(for: settings)
    }

    private func matchingPresetID(for settings: ConversionSettings) -> UUID? {
        presets.first { $0.matches(settings) }?.id
    }

    private func gainPercentage(for item: FileConversionItem) -> Double? {
        guard case .success(_, let outputSize) = item.status, item.inputSize > 0 else { return nil }
        return (Double(outputSize - item.inputSize) / Double(item.inputSize)) * 100
    }

}
