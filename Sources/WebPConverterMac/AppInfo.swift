import Foundation

/// App metadata and legal links surfaced in Settings.
enum AppInfo {
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    /// Privacy policy shown in Settings and required by App Store Connect.
    /// Unlisted pages on the studio site (source: nodoo.studio, src/pages/orlo/).
    static func privacyPolicyURL(for language: AppLanguage) -> URL {
        page(language == .fr ? "confidentialite" : "privacy")
    }

    /// Support page (contact and FAQ), also the App Store Connect support URL.
    static func supportURL(for language: AppLanguage) -> URL {
        page(language == .fr ? "assistance" : "support")
    }

    private static func page(_ slug: String) -> URL {
        URL(string: "https://nodoo.studio/orlo/\(slug)/")!
    }
}
