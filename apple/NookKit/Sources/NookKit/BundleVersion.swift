import Foundation

/// Reads an app bundle's version from its Info.plist on disk, for the Mac app to notice a new version
/// installed over it (`brew upgrade`). See `apple/Mac/Relaunch.swift`.
public enum BundleVersion {
    /// CFBundleShortVersionString of an Info.plist, XML or binary (Xcode may write either).
    public static func shortVersion(plist data: Data) -> String? {
        guard let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let v = (dict["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespaces),
              !v.isEmpty else { return nil }
        return v
    }

    /// The version installed at `plist` now, when it's another than `running`. nil while the file is
    /// missing or half-written, as it is for a moment while an upgrade swaps the bundle.
    public static func installedOther(at plist: URL, running: String) -> String? {
        guard let data = try? Data(contentsOf: plist), let v = shortVersion(plist: data) else { return nil }
        return v == running ? nil : v
    }
}
