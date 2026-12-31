import Foundation
import GRDB

public enum Kind: String, Codable, CaseIterable, Sendable {
    case note, task, link, image, video, text
    /// Retired agent questions. The server may still send some until it soft-deletes them; the pull drops them.
    case question
}

public enum Quadrant: String, Codable, CaseIterable, Sendable {
    case `do`, plan, delegate, drop

    public var name: String {
        switch self {
        case .do: "Do"
        case .plan: "Plan"
        case .delegate: "Delegate"
        case .drop: "Drop"
        }
    }

    public var why: String {
        switch self {
        case .do: "Urgent and important"
        case .plan: "Important, not urgent"
        case .delegate: "Urgent, not important"
        case .drop: "Neither"
        }
    }
}

public typealias Millis = Int64

public func nowMillis() -> Millis { Millis(Date().timeIntervalSince1970 * 1000) }

/// An Item as in docs/api.md.
public struct Item: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "item"

    public var id: String
    public var kind: Kind
    public var title: String
    public var body: String
    public var meta: JSONObject
    public var quadrant: Quadrant?
    public var doneAt: Millis?
    public var inboxAt: Millis?
    public var createdAt: Millis
    public var updatedAt: Millis
    public var deletedAt: Millis?

    public init(
        id: String = newID(), kind: Kind, title: String, body: String = "", meta: JSONObject = [:],
        quadrant: Quadrant? = nil, doneAt: Millis? = nil, inboxAt: Millis? = nil,
        createdAt: Millis = nowMillis(), updatedAt: Millis? = nil, deletedAt: Millis? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.meta = meta
        self.quadrant = kind == .task ? quadrant : nil
        self.doneAt = doneAt
        self.inboxAt = inboxAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deletedAt = deletedAt
    }

    public var isDone: Bool { doneAt != nil }


    /// Tags kept in `meta.tags` (docs/api.md: optional `string[]`, without the `#`).
    public var tags: [String] {
        get { if case .array(let a)? = meta["tags"] { a.compactMap(\.stringValue) } else { [] } }
        set { meta["tags"] = newValue.isEmpty ? nil : .array(newValue.map { .string($0) }) }
    }

    /// First line of the body, used as the secondary line in rows.
    public var subtitle: String {
        body.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
    }

    /// `meta.day` for day notes.
    public var day: String? { meta["day"]?.stringValue }
    public var url: String? { meta["url"]?.stringValue }

    /// Text and notes swap kinds: "Move to Notes" turns a text entry into a note, "Move to Library" the reverse.
    /// Day notes stay notes.
    public func canMove(to kind: Kind) -> Bool {
        switch (self.kind, kind) {
        case (.text, .note): true
        case (.note, .text): day == nil
        default: false
        }
    }

    /// The kind "Move to Notes" turns this item into, if it can move. Nothing moves to the Library any more: it holds
    /// only links, images and videos, and text entries already read as notes.
    public var moveKind: Kind? { canMove(to: .note) ? .note : nil }
}

/// A day planner block.
public struct Block: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "block"

    public var id: String
    public var date: String
    public var startMin: Int
    public var endMin: Int
    public var itemId: String?
    public var title: String
    public var updatedAt: Millis
    public var deletedAt: Millis?

    public init(id: String = newID(), date: String, startMin: Int, endMin: Int, itemId: String? = nil,
                title: String, updatedAt: Millis = nowMillis(), deletedAt: Millis? = nil) {
        self.id = id
        self.date = date
        self.startMin = startMin
        self.endMin = endMin
        self.itemId = itemId
        self.title = title
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

/// A mention from one item to another: derived from bodies by the server on push and by `Store.save` locally.
public struct MentionLink: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "link"
    public var fromId: String
    public var toId: String
    public var createdAt: Millis

    public init(fromId: String, toId: String, createdAt: Millis = nowMillis()) {
        self.fromId = fromId
        self.toId = toId
        self.createdAt = createdAt
    }
}

/// `#tag` words in typed text: `Tags.parse("Call mum #home #Family")` is `("Call mum", ["home", "Family"])`.
/// A tag starts at the text's start or after whitespace, so a URL's `#fragment` stays put. Text that is only tags
/// keeps its title.
public enum Tags {
    public static func parse(_ text: String) -> (title: String, tags: [String]) {
        var words: [Substring] = []
        var tags: [String] = []
        for word in text.split(separator: " ", omittingEmptySubsequences: false) {
            if let tag = tag(word) { if !tags.contains(tag) { tags.append(tag) } } else { words.append(word) }
        }
        let title = words.joined(separator: " ").replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? (text.trimmingCharacters(in: .whitespaces), []) : (title, tags)
    }

    static func tag(_ word: Substring) -> String? {
        guard word.count > 1, word.first == "#" else { return nil }
        let name = word.dropFirst()
        return name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) && name.contains(where: \.isLetter) ? String(name) : nil
    }

    /// Tags as stored: trimmed, without `#`, blanks and repeats dropped (case-insensitively).
    public static func clean(_ tags: [String]) -> [String] {
        var out: [String] = []
        for t in tags {
            let t = t.trimmingCharacters(in: .whitespaces).drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, !out.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) { out.append(t) }
        }
        return out
    }
}

public func newID() -> String { UUID().uuidString.lowercased() }

/// `YYYY-MM-DD` in the current calendar.
public func dayString(_ date: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
