import SwiftUI

struct HeaderView: View {
    let currentLanguage: AppLanguage
    let onAddFiles: () -> Void
    let onSettings: () -> Void
    @Binding var appTheme: Int

    private var appIcon: NSImage? {
        NSApp.applicationIconImage
    }

    var body: some View {
        HStack(spacing: 12) {
            titleGroup

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                themeToggle
                addButton
                settingsButton
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 16)
    }

    private var titleGroup: some View {
        HStack(spacing: 12) {
            if let icon = appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
            } else {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(OrloColors.accent)
            }

            Text(L10n.text("app.header.title", language: currentLanguage))
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(OrloColors.title)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var addButton: some View {
        Button(action: onAddFiles) {
            HStack(spacing: 8) {
                Image(systemName: "photo.badge.plus")
                Text(L10n.text("button.add_files", language: currentLanguage))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(OrloColors.accent.opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var themeToggle: some View {
        HStack(spacing: 6) {
            Button {
                appTheme = appTheme == 1 ? 0 : 1
            } label: {
                Image(systemName: "sun.max.fill")
                    .frame(width: 24, height: 24)
                    .foregroundStyle(appTheme == 1 ? OrloColors.title : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(L10n.text("theme.light", language: currentLanguage))

            Button {
                appTheme = appTheme == 2 ? 0 : 2
            } label: {
                Image(systemName: "moon.fill")
                    .frame(width: 24, height: 24)
                    .foregroundStyle(appTheme == 2 ? OrloColors.title : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(L10n.text("theme.dark", language: currentLanguage))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(OrloColors.controlBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var settingsButton: some View {
        Button(action: onSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 16, weight: .medium))
        }
        .buttonStyle(.plain)
        .help(L10n.text("settings.menu", language: currentLanguage))
    }
}
