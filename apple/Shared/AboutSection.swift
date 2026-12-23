import SwiftUI

/// The app's version and build, last in Settings on both platforms.
struct AboutSection: View {
    var body: some View {
        Section {
            LabeledContent("Version", value: Self.version)
                .textSelection(.enabled)
                .accessibilityIdentifier("settings.version")
        }
    }

    /// "0.2.4 (31)": CFBundleShortVersionString and CFBundleVersion, which release.yml sets from the tag and run number.
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
