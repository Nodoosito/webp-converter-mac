import Accelerate
import CoreGraphics
import Foundation
import libwebp

/// Encodes images to WebP with the embedded libwebp.
///
/// macOS ImageIO can read WebP but has no WebP writer, so encoding goes through
/// libwebp compiled into the app (no external binary — App Store sandbox safe).
/// Optional ICC, EXIF and XMP payloads are muxed into the WebP container.
enum WebPEncoder {
    struct Options {
        /// 0...1, mapped to libwebp's 0...100 scale.
        var quality: Double
        var lossless = false
        var iccProfile: Data?
        var exif: Data?
        var xmp: Data?
    }

    enum EncodingError: LocalizedError {
        case invalidConfiguration
        case pixelBufferUnavailable
        case importFailed
        case encodingFailed(code: UInt32)
        case muxFailed

        var errorDescription: String? {
            switch self {
            case .invalidConfiguration:
                return "Réglages d'encodage WebP invalides."
            case .pixelBufferUnavailable:
                return "Impossible de préparer les pixels de l'image."
            case .importFailed:
                return "L'encodeur WebP n'a pas pu lire les pixels de l'image."
            case .encodingFailed(let code):
                return "L'encodage WebP a échoué (code \(code))."
            case .muxFailed:
                return "Impossible d'intégrer le profil couleur ou les métadonnées au fichier WebP."
            }
        }
    }

    static func encode(_ image: CGImage, options: Options) throws -> Data {
        var config = WebPConfig()
        let quality = Float(min(max(options.quality, 0), 1) * 100)
        guard WebPConfigPreset(&config, WEBP_PRESET_DEFAULT, quality) != 0 else {
            throw EncodingError.invalidConfiguration
        }
        config.lossless = options.lossless ? 1 : 0
        config.method = 4          // cwebp's default speed/size trade-off
        config.use_sharp_yuv = 1   // sharper colour edges, notably on saturated detail
        guard WebPValidateConfig(&config) != 0 else {
            throw EncodingError.invalidConfiguration
        }

        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        let hasAlpha = image.hasAlphaChannel
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)

        // Draw into an 8-bit RGBA buffer in the image's own RGB space: the
        // pipeline already rendered it into the target colour space.
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: space,
                bitmapInfo: hasAlpha
                    ? CGImageAlphaInfo.premultipliedLast.rawValue
                    : CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

            if hasAlpha {
                // libwebp expects straight (non-premultiplied) alpha.
                var vBuffer = vImage_Buffer(
                    data: buffer.baseAddress,
                    height: vImagePixelCount(height),
                    width: vImagePixelCount(width),
                    rowBytes: bytesPerRow
                )
                vImageUnpremultiplyData_RGBA8888(&vBuffer, &vBuffer, vImage_Flags(kvImageNoFlags))
            }
            return true
        }
        guard drawn else { throw EncodingError.pixelBufferUnavailable }

        var picture = WebPPicture()
        guard WebPPictureInit(&picture) != 0 else { throw EncodingError.invalidConfiguration }
        picture.width = Int32(width)
        picture.height = Int32(height)
        picture.use_argb = 1
        defer { WebPPictureFree(&picture) }

        let imported = pixels.withUnsafeBufferPointer { buffer -> Int32 in
            hasAlpha
                ? WebPPictureImportRGBA(&picture, buffer.baseAddress, Int32(bytesPerRow))
                : WebPPictureImportRGBX(&picture, buffer.baseAddress, Int32(bytesPerRow))
        }
        guard imported != 0 else { throw EncodingError.importFailed }

        var writer = WebPMemoryWriter()
        WebPMemoryWriterInit(&writer)
        defer { WebPMemoryWriterClear(&writer) }

        let encoded = withUnsafeMutablePointer(to: &writer) { writerPointer -> Int32 in
            picture.writer = WebPMemoryWrite
            picture.custom_ptr = UnsafeMutableRawPointer(writerPointer)
            return WebPEncode(&config, &picture)
        }
        guard encoded != 0, let memory = writer.mem, writer.size > 0 else {
            throw EncodingError.encodingFailed(code: picture.error_code.rawValue)
        }

        let bitstream = Data(bytes: memory, count: writer.size)
        return try mux(bitstream, options: options)
    }

    /// Wraps the bitstream in an extended WebP container carrying the optional
    /// ICC / EXIF / XMP chunks. Returns the bitstream untouched when there are none.
    private static func mux(_ bitstream: Data, options: Options) throws -> Data {
        let chunks: [(fourCC: String, payload: Data)] = [
            ("ICCP", options.iccProfile),
            ("EXIF", options.exif),
            ("XMP ", options.xmp)
        ].compactMap { fourCC, payload in
            guard let payload, !payload.isEmpty else { return nil }
            return (fourCC, payload)
        }
        guard !chunks.isEmpty else { return bitstream }

        guard let mux = WebPMuxNew() else { throw EncodingError.muxFailed }
        defer { WebPMuxDelete(mux) }

        let imageSet = bitstream.withUnsafeBytes { raw -> Bool in
            var data = WebPData(bytes: raw.bindMemory(to: UInt8.self).baseAddress, size: raw.count)
            return WebPMuxSetImage(mux, &data, 1) == WEBP_MUX_OK
        }
        guard imageSet else { throw EncodingError.muxFailed }

        for chunk in chunks {
            let chunkSet = chunk.payload.withUnsafeBytes { raw -> Bool in
                var data = WebPData(bytes: raw.bindMemory(to: UInt8.self).baseAddress, size: raw.count)
                return WebPMuxSetChunk(mux, chunk.fourCC, &data, 1) == WEBP_MUX_OK
            }
            guard chunkSet else { throw EncodingError.muxFailed }
        }

        var assembled = WebPData()
        guard WebPMuxAssemble(mux, &assembled) == WEBP_MUX_OK, let bytes = assembled.bytes else {
            throw EncodingError.muxFailed
        }
        defer { WebPDataClear(&assembled) }
        return Data(bytes: bytes, count: assembled.size)
    }
}

extension CGImage {
    var hasAlphaChannel: Bool {
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }
}
