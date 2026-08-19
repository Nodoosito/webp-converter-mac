import SwiftUI
import AppKit

/// Design tokens for Orlo.
///
/// Brand hues are exposed as fixed constants (`primary`, `lightBlue`, …) while
/// every token used for surfaces and text is *adaptive*: it resolves to a
/// light or dark value following the effective appearance (driven by
/// `.preferredColorScheme`). This is the single source of truth for colors —
/// views must not hard-code hex literals anymore.
///
/// Reuses the existing `Color(hex:)` initializer (see `Extensions/Color+Hex.swift`);
/// nothing here redeclares it.
enum OrloColors {

    // MARK: Brand constants (fixed hues)

    static let primary = Color(hex: "#4B708C")
    static let lightBlue = Color(hex: "#8DB3CE")
    static let lightBackground = Color(hex: "#E6E8E9")
    static let darkBackground = Color(hex: "#050A12")

    // MARK: Adaptive semantic tokens

    /// Accent used for icons and the primary action fill.
    static let accent = adaptive(light: "#8DB3CE", dark: "#6F98B9")

    /// App / header title text.
    static let title = adaptive(light: "#476E8D", dark: "#AECBE2")

    /// Background of grouped controls (e.g. the theme toggle pill).
    static let controlBackground = adaptive(light: "#C8D6E0", dark: "#1C2A3A")

    /// Fill of a Liquid Glass card (alpha baked in).
    static let cardFill = adaptive(light: "#8DB3CE", dark: "#8DB3CE", lightAlpha: 0.18, darkAlpha: 0.10)

    /// Thin translucent stroke around a Liquid Glass card.
    static let cardStroke = adaptive(light: "#FFFFFF", dark: "#FFFFFF", lightAlpha: 0.25, darkAlpha: 0.12)

    // MARK: Composite tokens

    /// Full-window background gradient, adaptive to appearance.
    static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                adaptive(light: "#8DB3CE", dark: "#1A2E42", lightAlpha: 0.35, darkAlpha: 0.55),
                adaptive(light: "#4B708C", dark: "#050A12", lightAlpha: 0.15, darkAlpha: 0.85)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: Helpers

    /// Builds a Color that resolves to `light` or `dark` (hex) depending on the
    /// effective appearance, with optional per-appearance alpha.
    private static func adaptive(
        light: String,
        dark: String,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(orloHex: isDark ? dark : light)
                .withAlphaComponent(isDark ? darkAlpha : lightAlpha)
        })
    }
}

private extension NSColor {
    /// Parses a `#RRGGBB` string into an opaque sRGB color.
    /// Kept private to this file so it never collides with `Color(hex:)`.
    convenience init(orloHex hex: String) {
        let sanitized = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: sanitized).scanHexInt64(&value)
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xff) / 255,
            green: CGFloat((value >> 8) & 0xff) / 255,
            blue: CGFloat(value & 0xff) / 255,
            alpha: 1
        )
    }
}
