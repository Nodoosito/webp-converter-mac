import AppKit
import UniformTypeIdentifiers

struct FileService {
    /// Accepted sources. `.rawImage` covers every camera RAW format macOS can
    /// develop (Canon, Nikon, Sony, Fujifilm, DNG…), matched by conformance.
    static let supportedTypes: [UTType] = [.jpeg, .png, .heic, .heif, .tiff, .rawImage]

    @MainActor
    func openImagePanel() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.supportedTypes
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.text("panel.add")

        return panel.runModal() == .OK ? panel.urls : []
    }

    @MainActor
    func openOutputFolderPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.text("button.choose")
        panel.message = L10n.text("panel.output.message")

        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    func openLogoPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L10n.text("watermark.logo.panel_message")

        return panel.runModal() == .OK ? panel.url : nil
    }

    func acceptedImageURLs(from providers: [NSItemProvider]) async -> [URL] {
        var urls: [URL] = []

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            guard let droppedURL = try? await provider.loadFileURL() else {
                continue
            }

            if isDirectory(url: droppedURL) {
                urls.append(contentsOf: supportedImagesRecursively(in: droppedURL))
            } else if isSupportedImage(url: droppedURL) {
                urls.append(droppedURL)
            }
        }

        return urls
    }

    func isSupportedImage(url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
            return false
        }
        return Self.supportedTypes.contains { type.conforms(to: $0) }
    }

    func fileSize(for url: URL) -> Int64 {
        guard
            let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
            let fileSize = values.fileSize
        else { return 0 }

        return Int64(fileSize)
    }

    private func isDirectory(url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func supportedImagesRecursively(in folderURL: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [URL] = []

        for case let fileURL as URL in enumerator {
            guard
                let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey]),
                values.isRegularFile == true,
                isSupportedImage(url: fileURL)
            else {
                continue
            }

            results.append(fileURL)
        }

        return results
    }
}
