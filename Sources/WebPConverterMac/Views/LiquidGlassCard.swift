import SwiftUI

/// A translucent "Liquid Glass" surface: a frosted material base tinted with the
/// Orlo accent and outlined by a thin translucent stroke.
///
/// `cornerRadius` and `padding` are configurable (spec: 12–18pt) so nested
/// panels can dial their depth — a container uses a larger radius, an inner
/// panel a slightly smaller one.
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
            .background(shape.fill(OrloColors.cardFill))
            .background(shape.fill(.ultraThinMaterial))
            .overlay(shape.stroke(OrloColors.cardStroke, lineWidth: 1))
            .clipShape(shape)
    }
}
