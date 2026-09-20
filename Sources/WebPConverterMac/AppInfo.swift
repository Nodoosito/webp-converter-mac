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
    /// TODO: replace with the real hosted URL before submission.
    static let privacyPolicyURL = URL(string: "https://nodoostudio.com/orlo/confidentialite")!
}
