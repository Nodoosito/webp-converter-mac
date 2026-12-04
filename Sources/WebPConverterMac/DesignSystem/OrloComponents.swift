import SwiftUI

// MARK: - Branded window ground

/// Orlo ground behind the whole window: navy in dark mode, the light grey of
/// the charte in light mode, with a soft blue glow that Liquid Glass refracts.
struct OrloBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [OrloColors.groundTop, OrloColors.groundBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(gradient: Gradient(colors: [OrloColors.groundGlow, .clear]),
                           center: .topLeading, startRadius: 0, endRadius: 720)
            RadialGradient(gradient: Gradient(colors: [OrloColors.groundGlow.opacity(0.6), .clear]),
                           center: .bottomTrailing, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Liquid Glass with a fallback

extension View {
    /// Real Liquid Glass on macOS 26+, a translucent material on macOS 14–15.
    @ViewBuilder
    func orloGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(orloGlassStyle(tint: tint, interactive: interactive), in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(OrloColors.line, lineWidth: 1))
        }
    }

    @available(macOS 26.0, *)
    private func orloGlassStyle(tint: Color?, interactive: Bool) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }

    /// Prominent action (e.g. "Convert"): tinted glass on macOS 26+.
    @ViewBuilder
    func orloProminentButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    /// Secondary action rendered as a glass button on macOS 26+.
    @ViewBuilder
    func orloGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}
