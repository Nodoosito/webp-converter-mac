import Foundation

/// Hands out unique output file URLs, safely across concurrent conversions.
///
/// Checking only the disk is not enough once files convert in parallel: two
/// "photo.jpg" from different folders could both pick "photo.webp" before
/// either is written. Every name handed out is remembered for the whole batch.
final class OutputNameReserver: @unchecked Sendable {
    private let lock = NSLock()
    private var reserved = Set<String>()

    func reserveURL(forBaseName baseName: String, in folder: URL, pathExtension: String) -> URL {
        lock.lock()
        defer { lock.unlock() }

        var candidate = folder.appendingPathComponent(baseName).appendingPathExtension(pathExtension)
        var index = 1
        while reserved.contains(candidate.path) || FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder
                .appendingPathComponent("\(baseName) (\(index))")
                .appendingPathExtension(pathExtension)
            index += 1
        }
        reserved.insert(candidate.path)
        return candidate
    }
}
