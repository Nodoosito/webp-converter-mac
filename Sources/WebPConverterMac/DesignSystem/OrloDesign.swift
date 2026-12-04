import SwiftUI
import AppKit

/// Orlo brand palette (charte) — single source of truth for colours.
///
/// The interface is built from native macOS controls; the brand comes through
/// the tint (every slider, toggle, selection and prominent button takes the
/// Orlo blue) and the branded window ground that Liquid Glass refracts.
/// Reuses the existing `Color(hex:)` initializer (Extensions/Color+Hex.swift).
enum OrloColors {

    // MARK: Charte (fixed — do not change)

    static let primary = Color(hex: "#4B708C")
    static let lightBlue = Color(hex: "#8DB3CE")
    static let lightBackground = Color(hex: "#E6E8E9")
    static let darkBackground = Color(hex: "#050A12")

    // MARK: Tint

    /// App-wide accent: the deep Orlo blue in light mode (contrast on light
    /// grounds), the light Orlo blue in dark mode.
    static let tint = adaptive(light: "#4B708C", dark: "#8DB3CE")
    static let accentGradient = LinearGradient(colors: [primary, lightBlue], startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Window ground

    static let groundTop = adaptive(light: "#F1F3F4", dark: "#0B1726")
    static let groundBottom = adaptive(light: "#E6E8E9", dark: "#050A12")
    static let groundGlow = adaptive(light: "#8DB3CE", dark: "#1B3A58", lightAlpha: 0.32, darkAlpha: 0.55)

    // MARK: Surfaces & lines (custom pieces such as the comparator)

    static let well = adaptive(light: "#FFFFFF", dark: "#0E1826", lightAlpha: 0.55, darkAlpha: 0.65)
    static let line = adaptive(light: "#4B708C", dark: "#8DB3CE", lightAlpha: 0.20, darkAlpha: 0.16)

    // MARK: Semantic

    static let good = adaptive(light: "#23966F", dark: "#5FD0A6")
    static let warn = adaptive(light: "#B86E1F", dark: "#E0A45C")
    static let bad = adaptive(light: "#C6414D", dark: "#E4707A")

    // MARK: Helper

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
