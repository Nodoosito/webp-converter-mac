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
    /// Unlisted page on the studio site; source text in docs/privacy-policy.md.
    static let privacyPolicyURL = URL(string: "https://nodoo.studio/orlo/confidentialite")!
}
