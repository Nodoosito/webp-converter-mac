import SwiftUI

/// A raised surface: opaque token background, a hairline border, a subtle top
/// edge highlight (the "glass" rim) and a soft drop shadow for elevation.
///
/// `cornerRadius` and `padding` are configurable (12–18pt) so nested panels can
/// dial their depth.
struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat
    var padding: CGFloat
    let content: Content

    init(
        cornerRadius: CGFloat = 16,
        padding: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        content
            .padding(padding)
            .background(OrloColors.surface, in: shape)
            .overlay(shape.strokeBorder(OrloColors.line, lineWidth: 1))
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [OrloColors.edge, .clear], startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
            )
            .shadow(color: OrloColors.cardShadow, radius: 22, x: 0, y: 14)
    }
}
