import AppKit
import ImageIO

/// Loads and caches downscaled thumbnails off the main thread.
///
/// Replaces the previous synchronous `NSImage(contentsOf:)` calls made inside
/// SwiftUI row bodies, which decoded full-resolution images on the main actor
/// and froze the UI on large queues.
actor ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let cache = NSCache<NSURL, NSImage>()

    func thumbnail(for url: URL, maxPixel: Int) -> NSImage? {
        let key = url as NSURL
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let image = Self.makeThumbnail(url: url, maxPixel: maxPixel) else {
            return nil
        }
        cache.setObject(image, forKey: key)
        return image
    }

    private nonisolated static func makeThumbnail(url: URL, maxPixel: Int) -> NSImage? {
        // "IfAbsent" reuses the preview embedded in RAW and JPEG files instead of
        // developing the full image — a RAW thumbnail is then instant.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
