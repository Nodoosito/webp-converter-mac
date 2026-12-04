import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum ConversionError: LocalizedError {
    case unableToReadImage
    case outputFolderUnavailable
    case unableToRender
    case unableToWrite(details: String)

    var errorDescription: String? {
        switch self {
        case .unableToReadImage:
            return "Impossible de lire l'image source."
        case .outputFolderUnavailable:
            return "Le dossier de sortie est indisponible ou inaccessible."
        case .unableToRender:
            return "Impossible de préparer l'image pour la conversion."
        case .unableToWrite(let details):
            return "Impossible d'écrire le fichier WebP. \(details)"
        }
    }
}

/// Converts images to WebP.
///
/// Pipeline: ImageIO decodes the source (applying its orientation and
/// downsampling close to the target size), Core Graphics renders it to sRGB at
/// the exact output size, and the embedded libwebp encodes it.
struct ImageConversionService: Sendable {
    /// - Parameters:
    ///   - sequenceNumber: 1-based position in the batch, for the `{n}` token.
    ///   - batchSize: number of files in the batch, for `{n}` zero padding.
    ///   - reserver: shared by every conversion of a batch so parallel
    ///     conversions never pick the same output name.
    func convert(
        inputURL: URL,
        settings: ConversionSettings,
        outputFolder: URL,
        sequenceNumber: Int = 1,
        batchSize: Int = 1,
        reserver: OutputNameReserver = OutputNameReserver()
    ) throws -> (outputURL: URL, outputSize: Int64) {
        guard FileManager.default.fileExists(atPath: outputFolder.path) else {
            throw ConversionError.outputFolderUnavailable
        }

        guard let source = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw ConversionError.unableToReadImage
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        guard let sourceSize = Self.orientedPixelSize(from: properties) else {
            throw ConversionError.unableToReadImage
        }

        let targetSize = settings.resizeSettings.targetSize(for: sourceSize)
        guard let decoded = Self.decodeOriented(source, sourceSize: sourceSize, targetSize: targetSize) else {
            throw ConversionError.unableToReadImage
        }
        let output = Self.outputColorSpace(for: settings.colorProfile, decoded: decoded)
        // Resize → sharpen → watermark: the watermark itself is never sharpened.
        guard let resized = Self.render(decoded, to: targetSize, in: output.space),
              let sharpened = Sharpener.sharpen(resized, level: settings.sharpening, in: output.space),
              let rendered = WatermarkRenderer.apply(
                settings.watermark,
                logo: settings.watermarkLogo?.image,
                to: sharpened,
                in: output.space
              ) else {
            throw ConversionError.unableToRender
        }

        let metadata = MetadataWriter.payload(
            from: source,
            properties: properties,
            outputSize: targetSize,
            policy: settings.metadataPolicy
        )

        let data = try WebPEncoder.encode(
            rendered,
            options: WebPEncoder.Options(
                quality: settings.quality,
                iccProfile: output.iccProfile,
                exif: metadata?.exif,
                xmp: metadata?.xmp
            )
        )

        let baseName = OutputNamer.baseName(
            mode: settings.suffixMode,
            pattern: settings.namingPattern,
            context: OutputNamer.Context(
                originalName: inputURL.deletingPathExtension().lastPathComponent,
                presetName: settings.selectedPresetName,
                width: rendered.width,
                height: rendered.height,
                captureDate: Self.captureDate(of: inputURL, properties: properties),
                quality: settings.quality,
                sequenceNumber: sequenceNumber,
                batchSize: batchSize
            )
        )
        let outputURL = reserver.reserveURL(forBaseName: baseName, in: outputFolder, pathExtension: "webp")
        do {
            try data.write(to: outputURL, options: .withoutOverwriting)
        } catch {
            throw ConversionError.unableToWrite(details: error.localizedDescription)
        }

        return (outputURL, Int64(data.count))
    }

    // MARK: Decode & render

    /// Pixel size of the source once its EXIF orientation is applied.
    static func orientedPixelSize(from properties: [CFString: Any]) -> CGSize? {
        guard let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else {
            return nil
        }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        // Orientations 5–8 rotate the image by 90°, swapping its axes.
        return (5...8).contains(orientation)
            ? CGSize(width: height, height: width)
            : CGSize(width: width, height: height)
    }

    /// Decodes the image upright, letting ImageIO downsample during decoding
    /// when the output is smaller — much faster and lighter on memory for large
    /// photos. Never decodes below what the target needs on either axis.
    private static func decodeOriented(_ source: CGImageSource, sourceSize: CGSize, targetSize: CGSize) -> CGImage? {
        let scale = min(1, max(targetSize.width / sourceSize.width, targetSize.height / sourceSize.height))
        let longEdge = max(sourceSize.width, sourceSize.height) * scale
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(longEdge.rounded(.up)))
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Colour space to render into, and the ICC profile to embed. sRGB is the
    /// web default and stays untagged; anything else carries its profile so
    /// browsers and viewers display it correctly.
    static func outputColorSpace(
        for profile: ColorProfile,
        decoded: CGImage
    ) -> (space: CGColorSpace, iccProfile: Data?) {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

        func tagged(_ space: CGColorSpace?) -> (space: CGColorSpace, iccProfile: Data?) {
            // Fall back to sRGB for spaces that cannot be embedded or that an
            // 8-bit file would mangle (linear / extended range).
            guard let space,
                  space.model == .rgb,
                  space.name != CGColorSpace.sRGB,
                  !CGColorSpaceUsesExtendedRange(space),
                  !((space.name as String?) ?? "").localizedCaseInsensitiveContains("linear"),
                  let icc = space.copyICCData() as Data? else {
                return (sRGB, nil)
            }
            return (space, icc)
        }

        switch profile {
        case .sRGB:
            return (sRGB, nil)
        case .displayP3:
            return tagged(CGColorSpace(name: CGColorSpace.displayP3))
        case .original:
            return tagged(decoded.colorSpace)
        }
    }

    /// Draws the image at the exact output size into an 8-bit RGB context in
    /// `space`, converting its colours (ColorSync) and normalising the pixel
    /// format (grayscale, CMYK and 16-bit sources all end up as 8-bit RGB).
    private static func render(_ image: CGImage, to size: CGSize, in space: CGColorSpace) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: image.hasAlphaChannel
                ? CGImageAlphaInfo.premultipliedLast.rawValue
                : CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    // MARK: Naming

    /// Capture date from EXIF, else the file's creation or modification date.
    private static func captureDate(of url: URL, properties: [CFString: Any]) -> Date? {
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        if let date = OutputNamer.captureDate(fromEXIF: exif?[kCGImagePropertyExifDateTimeOriginal] as? String) {
            return date
        }
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return values?.creationDate ?? values?.contentModificationDate
    }
}
