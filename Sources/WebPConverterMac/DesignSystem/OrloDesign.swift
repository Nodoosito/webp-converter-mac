import SwiftUI
import AppKit

/// Design tokens for Orlo — dark-hero visual system built on the fixed Orlo
/// blues. Brand hues are constants; every surface/text token is adaptive so the
/// light theme derives from the same system. Single source of truth: views must
/// not hard-code hex literals.
///
/// Reuses the existing `Color(hex:)` initializer (Extensions/Color+Hex.swift).
enum OrloColors {

    // MARK: Brand constants (fixed — do not change)

    static let primary = Color(hex: "#4B708C")
    static let lightBlue = Color(hex: "#8DB3CE")

    // MARK: Accents

    static let accent = lightBlue
    static let accentDeep = primary
    static let knob = Color(hex: "#EAF2F9")
    static let onAccent = Color(hex: "#06101D")

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [primary, lightBlue], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Grounds

    static let bgTop = adaptive(light: "#D3E0EE", dark: "#0A1524")
    static let bgBottom = adaptive(light: "#B9CBDF", dark: "#050A12")
    static let glow = adaptive(light: "#8DB3CE", dark: "#16324E", lightAlpha: 0.45, darkAlpha: 0.55)

    // MARK: Surfaces

    static let surface = adaptive(light: "#FFFFFF", dark: "#0E1826")
    static let surface2 = adaptive(light: "#EEF3FA", dark: "#132234")
    static let surface3 = adaptive(light: "#DEE8F3", dark: "#18293D")

    // MARK: Lines & edges

    static let line = adaptive(light: "#4B708C", dark: "#8DB3CE", lightAlpha: 0.24, darkAlpha: 0.12)
    static let lineStrong = adaptive(light: "#4B708C", dark: "#8DB3CE", lightAlpha: 0.38, darkAlpha: 0.22)
    static let edge = adaptive(light: "#FFFFFF", dark: "#FFFFFF", lightAlpha: 0.85, darkAlpha: 0.06)

    // MARK: Text

    static let text = adaptive(light: "#12222F", dark: "#E7EEF5")
    static let text2 = adaptive(light: "#4B647A", dark: "#93A6B8")
    static let text3 = adaptive(light: "#8296A8", dark: "#5E7186")

    // MARK: Semantic

    static let good = adaptive(light: "#2FA986", dark: "#5FD0A6")
    static let warn = adaptive(light: "#C77F2E", dark: "#E0A45C")
    static let bad = adaptive(light: "#C6414D", dark: "#E4707A")

    // MARK: Shadows

    static let cardShadow = adaptive(light: "#2E4A66", dark: "#000000", lightAlpha: 0.24, darkAlpha: 0.70)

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
