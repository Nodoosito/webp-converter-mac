import CoreGraphics
import CoreText
import Foundation

/// Stamps a text or logo watermark on the final image. Sizes are relative to
/// the photo, so the result looks the same whatever the output resolution.
enum WatermarkRenderer {
    static func apply(
        _ watermark: WatermarkSettings,
        logo: CGImage?,
        to image: CGImage,
        in space: CGColorSpace
    ) -> CGImage? {
        guard watermark.isEnabled else { return image }
        let canvas = CGSize(width: image.width, height: image.height)

        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: image.hasAlphaChannel
                ? CGImageAlphaInfo.premultipliedLast.rawValue
                : CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return nil
        }
        context.draw(image, in: CGRect(origin: .zero, size: canvas))

        let targetWidth = canvas.width * CGFloat(min(max(watermark.relativeSize, 0.05), 0.5))
        let opacity = CGFloat(min(max(watermark.opacity, 0.1), 1))

        switch watermark.kind {
        case .text:
            drawText(watermark.text, width: targetWidth, opacity: opacity,
                     position: watermark.position, canvas: canvas, in: context)
        case .logo:
            if let logo {
                drawLogo(logo, width: targetWidth, opacity: opacity,
                         position: watermark.position, canvas: canvas, in: context)
            }
        }
        return context.makeImage()
    }

    // MARK: - Text

    private static func drawText(
        _ rawText: String,
        width targetWidth: CGFloat,
        opacity: CGFloat,
        position: WatermarkSettings.Position,
        canvas: CGSize,
        in context: CGContext
    ) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        // Measure at a reference size, then scale the font to the target width.
        let referenceSize: CGFloat = 100
        let referenceWidth = lineWidth(text, fontSize: referenceSize)
        guard referenceWidth > 0 else { return }
        let fontSize = max(8, referenceSize * targetWidth / referenceWidth)

        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, fontSize, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let white = CGColor(gray: 1, alpha: opacity)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): white
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))

        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let box = CGSize(width: width, height: ascent + descent)
        let origin = self.origin(for: box, at: position, canvas: canvas)

        context.saveGState()
        // A soft shadow keeps white text readable on bright skies and snow.
        context.setShadow(
            offset: CGSize(width: 0, height: -fontSize * 0.04),
            blur: fontSize * 0.1,
            color: CGColor(gray: 0, alpha: 0.35 * opacity)
        )
        context.textPosition = CGPoint(x: origin.x, y: origin.y + descent)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static func lineWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, fontSize, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attributed = NSAttributedString(
            string: text,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        )
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
    }

    // MARK: - Logo

    private static func drawLogo(
        _ logo: CGImage,
        width targetWidth: CGFloat,
        opacity: CGFloat,
        position: WatermarkSettings.Position,
        canvas: CGSize,
        in context: CGContext
    ) {
        guard logo.width > 0, logo.height > 0 else { return }
        let box = CGSize(width: targetWidth, height: targetWidth * CGFloat(logo.height) / CGFloat(logo.width))
        let origin = self.origin(for: box, at: position, canvas: canvas)

        context.saveGState()
        context.setAlpha(opacity)
        context.interpolationQuality = .high
        context.draw(logo, in: CGRect(origin: origin, size: box))
        context.restoreGState()
    }

    // MARK: - Layout

    /// Bottom-left origin of a box placed at `position`, inset by a margin of
    /// 3 % of the shorter side (Core Graphics y axis points up).
    static func origin(for box: CGSize, at position: WatermarkSettings.Position, canvas: CGSize) -> CGPoint {
        let margin = min(canvas.width, canvas.height) * 0.03
        let left = margin
        let centerX = (canvas.width - box.width) / 2
        let right = canvas.width - box.width - margin
        let bottom = margin
        let centerY = (canvas.height - box.height) / 2
        let top = canvas.height - box.height - margin

        switch position {
        case .topLeft: return CGPoint(x: left, y: top)
        case .top: return CGPoint(x: centerX, y: top)
        case .topRight: return CGPoint(x: right, y: top)
        case .left: return CGPoint(x: left, y: centerY)
        case .center: return CGPoint(x: centerX, y: centerY)
        case .right: return CGPoint(x: right, y: centerY)
        case .bottomLeft: return CGPoint(x: left, y: bottom)
        case .bottom: return CGPoint(x: centerX, y: bottom)
        case .bottomRight: return CGPoint(x: right, y: bottom)
        }
    }
}
