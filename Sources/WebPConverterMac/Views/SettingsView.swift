import SwiftUI

/// The app's Settings window (Orlo › Réglages…, ⌘,): language, appearance,
/// and About with the legal links.
struct SettingsView: View {
    @AppStorage(AppLanguage.storageKey) private var selectedLanguage = AppLanguage.fallback.rawValue
    @AppStorage("appTheme") private var appTheme: Int = 0

    private var language: AppLanguage { AppLanguage(rawValue: selectedLanguage) ?? .fallback }
    private func t(_ key: String) -> String { L10n.text(key, language: language) }

    var body: some View {
        Form {
            Section(t("settings.general")) {
                Picker(t("settings.language.title"), selection: $selectedLanguage) {
                    Text(t("settings.language.french")).tag(AppLanguage.fr.rawValue)
                    Text(t("settings.language.english")).tag(AppLanguage.en.rawValue)
                }
                Picker(t("settings.appearance"), selection: $appTheme) {
                    Text(t("appearance.system")).tag(0)
                    Text(t("appearance.light")).tag(1)
                    Text(t("appearance.dark")).tag(2)
                }
                .pickerStyle(.segmented)
            }

            Section {
                LabeledContent(t("settings.version")) {
                    Text(verbatim: "\(AppInfo.version) (\(AppInfo.build))")
                        .monospacedDigit()
                }
                Link(destination: AppInfo.supportURL(for: language)) {
                    Label(t("settings.support"), systemImage: "questionmark.circle")
                }
                Link(destination: AppInfo.privacyPolicyURL(for: language)) {
                    Label(t("settings.privacy_policy"), systemImage: "lock.shield")
                }
                DisclosureGroup(t("settings.licenses")) {
                    ScrollView {
                        Text(verbatim: Acknowledgements.libwebp)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 150)
                }
            } header: {
                Text(t("settings.about"))
            } footer: {
                Text(t("settings.copyright"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .preferredColorScheme(appTheme == 1 ? .light : appTheme == 2 ? .dark : nil)
    }
}
