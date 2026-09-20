import SwiftUI

@MainActor
struct HeaderView: View {
    let currentLanguage: AppLanguage
    let onAddFiles: () -> Void
    let onSettings: () -> Void
    @Binding var appTheme: Int

    var body: some View {
        HStack(spacing: 14) {
            brand

            Spacer(minLength: 12)

            themeToggle
            addButton
            settingsButton
        }
        .frame(height: 40)
    }

    private var appIcon: NSImage? { NSApp.applicationIconImage }

    private var brand: some View {
        HStack(spacing: 12) {
            logo
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
                .shadow(color: OrloColors.cardShadow, radius: 8, y: 3)

            Text(L10n.text("app.header.title", language: currentLanguage))
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(OrloColors.text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    @ViewBuilder
    private var logo: some View {
        if let icon = appIcon {
            Image(nsImage: icon)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(OrloColors.accentGradient)
                Image(systemName: "circle.righthalf.filled")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(OrloColors.onAccent)
            }
        }
    }

    private var themeToggle: some View {
        HStack(spacing: 2) {
            themeButton(icon: "sun.max.fill", value: 1)
            themeButton(icon: "moon.fill", value: 2)
        }
        .padding(3)
        .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
    }

    private func themeButton(icon: String, value: Int) -> some View {
        let isActive = appTheme == value
        return Button {
            appTheme = isActive ? 0 : value
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isActive ? OrloColors.accent : OrloColors.text3)
                .frame(width: 30, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isActive ? OrloColors.surface3 : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(L10n.text(value == 1 ? "theme.light" : "theme.dark", language: currentLanguage))
    }

    private var addButton: some View {
        Button(action: onAddFiles) {
            HStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 14, weight: .semibold))
                Text(L10n.text("button.add_files", language: currentLanguage))
            }
        }
        .buttonStyle(OrloPrimaryButtonStyle())
    }

    private var settingsButton: some View {
        Button(action: onSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(OrloColors.text2)
                .frame(width: 34, height: 34)
                .background(OrloColors.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrloColors.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(L10n.text("settings.menu", language: currentLanguage))
    }
}
