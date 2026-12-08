import Foundation
import UniformTypeIdentifiers

enum NSItemProviderAsyncError: LocalizedError {
    case invalidFileURLData
    case unsupportedDroppedItem

    var errorDescription: String? {
        switch self {
        case .invalidFileURLData:
            return L10n.text("error.drop.invalid_url")
        case .unsupportedDroppedItem:
            return L10n.text("error.drop.unsupported")
        }
    }
}

extension NSItemProvider {
    func loadFileURL() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                if let url = item as? URL {
                    continuation.resume(returning: url)
                    return
                }

                if let nsURL = item as? NSURL, let url = nsURL as URL? {
                    continuation.resume(returning: url)
                    return
                }

                if let data = item as? Data {
                    guard let droppedURL = URL(dataRepresentation: data, relativeTo: nil) else {
                        continuation.resume(throwing: NSItemProviderAsyncError.invalidFileURLData)
                        return
                    }

                    continuation.resume(returning: droppedURL)
                    return
                }

                continuation.resume(throwing: NSItemProviderAsyncError.unsupportedDroppedItem)
            }
        }
    }
}
