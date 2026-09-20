import SwiftUI

struct LanguageSelectionView: View {
    @Binding var selectedLanguage: String

    private var appIcon: NSImage? { NSApp.applicationIconImage }

    var body: some View {
        ZStack {
            OrloBackground()

            VStack(spacing: 28) {
                logo
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
                    .shadow(color: OrloColors.cardShadow, radius: 16, y: 6)

                VStack(spacing: 10) {
                    Text(L10n.text("app.name"))
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(OrloColors.text)
                    Text(L10n.text("language.selection.title"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(OrloColors.text2)
                    Text(L10n.text("language.selection.subtitle"))
                        .font(.system(size: 13))
                        .foregroundStyle(OrloColors.text3)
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

    @ViewBuilder
    private var logo: some View {
        if let icon = appIcon {
            Image(nsImage: icon).resizable().scaledToFill()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(OrloColors.accentGradient)
                Image(systemName: "circle.righthalf.filled")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(OrloColors.onAccent)
            }
        }
    }
}

private struct LanguageCard: View {
    let flag: String
    let title: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Text(flag).font(.system(size: 30))
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrloColors.text)
            }
            .frame(width: 156, height: 104)
            .background(OrloColors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(hovering ? OrloColors.accent : OrloColors.line, lineWidth: hovering ? 1.5 : 1)
            )
            .shadow(color: OrloColors.cardShadow, radius: hovering ? 18 : 12, y: 8)
        }
        .buttonStyle(.plain)
        .scaleEffect(hovering ? 1.02 : 1)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }
}
