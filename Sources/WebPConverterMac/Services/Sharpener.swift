import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

/// Output sharpening, applied after resizing like Lightroom's export
/// sharpening. Only luminance is sharpened, which avoids the colour fringes an
/// RGB unsharp mask creates around saturated edges.
enum Sharpener {
    /// Shared and thread-safe; creating a CIContext per image would be costly.
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func sharpen(_ image: CGImage, level: SharpeningLevel, in space: CGColorSpace) -> CGImage? {
        guard let strength = strength(for: level) else { return image }

        let input = CIImage(cgImage: image)
        let filter = CIFilter.sharpenLuminance()
        // Clamping avoids dark borders: the filter samples beyond the edges.
        filter.inputImage = input.clampedToExtent()
        filter.sharpness = strength.sharpness
        filter.radius = strength.radius

        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return context.createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: space)
    }

    private static func strength(for level: SharpeningLevel) -> (sharpness: Float, radius: Float)? {
        switch level {
        case .none: return nil
        case .light: return (0.25, 1.0)
        case .standard: return (0.45, 1.0)
        case .strong: return (0.7, 1.2)
        }
    }
}
