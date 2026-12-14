import AppKit

/// App version and the releases page. Hush never checks for updates itself:
/// "Check for Updates…" only opens the releases page in the user's browser.
enum AppInfo {
    static let releasesURL = URL(string: "https://github.com/blankfold/hush/releases/latest")!

    /// Marketing version, e.g. "1.0.0".
    static var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    /// Marketing version with build number, e.g. "1.0.0 (3)".
    static var version: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(shortVersion) (\(build))"
    }

    /// Opens the latest release in the default browser. No request is made by Hush.
    static func openReleasesPage() {
        NSWorkspace.shared.open(releasesURL)
    }
}
