import SwiftUI

/// First launch: pick the interface language, on the branded ground with
/// Liquid Glass cards.
struct LanguageSelectionView: View {
    @Binding var selectedLanguage: String

    private var appIcon: NSImage? { NSApp.applicationIconImage }

    var body: some View {
        ZStack {
            OrloBackground()

            VStack(spacing: 30) {
                if let appIcon {
                    Image(nsImage: appIcon)
                        .resizable()
                        .frame(width: 96, height: 96)
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                }

                VStack(spacing: 10) {
                    Text(L10n.text("app.name"))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                    Text(L10n.text("language.selection.title"))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(L10n.text("language.selection.subtitle"))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }

                HStack(spacing: 16) {
                    LanguageCard(flag: "🇫🇷", title: L10n.text("language.selection.french")) {
                        selectedLanguage = AppLanguage.fr.rawValue
                    }
                    LanguageCard(flag: "🇬🇧", title: L10n.text("language.selection.english")) {
                        selectedLanguage = AppLanguage.en.rawValue
                    }
                }
            }
            .padding(40)
        }
    }
}

private struct LanguageCard: View {
    let flag: String
    let title: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Text(flag).font(.system(size: 32))
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            .frame(width: 160, height: 108)
            .orloGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous),
                       tint: isHovering ? OrloColors.tint.opacity(0.35) : nil,
                       interactive: true)
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovering ? 1.03 : 1)
        .animation(.smooth(duration: 0.18), value: isHovering)
        .onHover { isHovering = $0 }
    }
}
