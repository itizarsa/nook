import Foundation
import GRDB

/// The owner's tags for the Share Extension, which has no database: `tags.json` in the App Group, rewritten by the app
/// whenever tags change.
public struct TagFile: Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var name: String
        public var count: Int
        /// When an item carrying it was last edited.
        public var lastUsed: Millis

        public init(name: String, count: Int, lastUsed: Millis) {
            self.name = name
            self.count = count
            self.lastUsed = lastUsed
        }
    }

    public let url: URL

    public init(url: URL) { self.url = url }

    /// Nil where the build has no App Group, and on the Mac, which has no Share Extension.
    public static func shared() -> TagFile? {
        #if os(iOS)
        AppGroup.containerURL.map { TagFile(url: $0.appendingPathComponent("tags.json")) }
        #else
        nil
        #endif
    }

    public func write(_ entries: [Entry]) {
        do { try JSONEncoder().encode(entries).write(to: url, options: .atomic) } catch { print("Nook could not write \(url.lastPathComponent): \(error)") }
    }

    /// Most recently used first; empty before the app has written any.
    public func read() -> [Entry] {
        let entries = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        return entries.sorted { ($0.lastUsed, $0.count) > ($1.lastUsed, $1.count) }
    }

    /// The names to offer under a tag field: those containing what's typed, or the recent ones, without the ones
    /// already picked.
    public static func choices(_ entries: [Entry], typed: String, picked: [String], limit: Int = 12) -> [String] {
        let typed = typed.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        return Array(entries.map(\.name)
            .filter { name in !picked.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
            .filter { typed.isEmpty || $0.localizedStandardContains(typed) }
            .prefix(limit))
    }
}
