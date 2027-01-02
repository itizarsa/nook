import Foundation
import GRDB

/// The Inbox, grouped as in PRODUCT.md.
public struct Inbox: Equatable, Sendable {
    /// Open tasks.
    public var todo: [Item] = []
    public var saved: [Item] = []
    /// Done tasks, out of To do and into the Completed section, newest done first.
    public var completed: [Item] = []

    public init() {}

    /// Open Do tasks, the "N tasks to do today" number.
    public var doOpen: Int { todo.filter { $0.quadrant == .do }.count }
    /// Items still waiting in the Inbox (the sidebar count).
    public var openCount: Int { todo.count + saved.count }
}

/// A tag and how many live items carry it.
public struct TagCount: Equatable, Hashable, Sendable {
    public var name: String
    public var count: Int
    public init(name: String, count: Int) { self.name = name; self.count = count }
}

public enum Queries {
    static let savedKinds: Set<Kind> = [.note, .link, .image, .video, .text]

    public static func inbox(_ db: Database) throws -> Inbox {
        let rows = try Item
            .filter(sql: "deletedAt IS NULL AND inboxAt IS NOT NULL AND kind != 'question'")
            .order(sql: "inboxAt DESC, createdAt DESC")
            .fetchAll(db)
        var inbox = Inbox()
        for item in rows {
            switch item.kind {
            case .task:
                if item.isDone { inbox.completed.append(item) } else { inbox.todo.append(item) }
            default:
                if item.day == nil { inbox.saved.append(item) }
            }
        }
        inbox.completed.sort { ($0.doneAt ?? 0) > ($1.doneAt ?? 0) }
        return inbox
    }

    /// Open tasks by quadrant. Done tasks are in `completed`.
    public static func matrix(_ db: Database) throws -> [Quadrant: [Item]] {
        let tasks = try Item
            .filter(sql: "deletedAt IS NULL AND kind = 'task' AND quadrant IS NOT NULL AND doneAt IS NULL")
            .order(sql: "createdAt")
            .fetchAll(db)
        var out: [Quadrant: [Item]] = [:]
        for q in Quadrant.allCases { out[q] = [] }
        for t in tasks { if let q = t.quadrant { out[q, default: []].append(t) } }
        return out
    }

    /// Done tasks across all quadrants, newest done first: the Matrix's Completed section.
    public static func completed(_ db: Database) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind = 'task' AND doneAt IS NOT NULL").order(sql: "doneAt DESC").fetchAll(db)
    }

    public static func blocks(_ db: Database, date: String) throws -> [Block] {
        try Block.filter(sql: "deletedAt IS NULL AND date = ?", arguments: [date]).order(sql: "startMin").fetchAll(db)
    }

    /// Each task's next block from `from` ("yyyy-MM-dd") on, by item id: when it's scheduled.
    public static func nextBlocks(_ db: Database, from: String) throws -> [String: Block] {
        let rows = try Block.filter(sql: "deletedAt IS NULL AND itemId IS NOT NULL AND date >= ?", arguments: [from])
            .order(sql: "date, startMin").fetchAll(db)
        var out: [String: Block] = [:]
        for b in rows where out[b.itemId!] == nil { out[b.itemId!] = b }
        return out
    }

    /// Dates in `dates` that have at least one block.
    public static func busyDates(_ db: Database, dates: [String]) throws -> Set<String> {
        guard !dates.isEmpty else { return [] }
        let marks = dates.map { _ in "?" }.joined(separator: ",")
        let rows = try String.fetchAll(db, sql: "SELECT DISTINCT date FROM block WHERE deletedAt IS NULL AND date IN (\(marks))", arguments: StatementArguments(dates))
        return Set(rows)
    }

    public static func dayNote(_ db: Database, date: String) throws -> Item? {
        try Item.filter(sql: "deletedAt IS NULL AND kind = 'note' AND json_extract(meta, '$.day') = ?", arguments: [date]).fetchOne(db)
    }

    public static func items(_ db: Database, kind: Kind) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind = ?", arguments: [kind.rawValue]).order(sql: "createdAt DESC").fetchAll(db)
    }

    /// Notes, plus `text` entries: the Library holds only links, images and videos, so a text capture (MCP's
    /// `kind: "text"`, a shared quote) reads as a note. It keeps its stored kind.
    public static func notes(_ db: Database) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind IN ('note','text') AND json_extract(meta, '$.day') IS NULL AND \(notScratchpad)").order(sql: "updatedAt DESC").fetchAll(db)
    }

    /// The Scratchpad (docs/api.md): the oldest live note with `meta.scratchpad: true`.
    public static func scratchpad(_ db: Database) throws -> Item? {
        try Item.filter(sql: "deletedAt IS NULL AND kind = 'note' AND json_extract(meta, '$.scratchpad') = 1")
            .order(sql: "createdAt, id").fetchOne(db)
    }

    /// Keeps Scratchpad notes out of the Notes list and search.
    static let notScratchpad = "json_extract(meta, '$.scratchpad') IS NOT 1"

    public static func library(_ db: Database) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind IN ('link','image','video')").order(sql: "createdAt DESC").fetchAll(db)
    }

    /// Every tag on a live item with how many items carry it, by name.
    public static func tags(_ db: Database) throws -> [TagCount] {
        try Row.fetchAll(db, sql: """
            SELECT tag.value AS name, COUNT(*) AS count FROM item, json_each(item.meta, '$.tags') AS tag
            WHERE item.deletedAt IS NULL AND json_type(item.meta, '$.tags') = 'array' AND tag.type = 'text' AND tag.value != ''
            GROUP BY tag.value ORDER BY tag.value COLLATE NOCASE
            """).map { TagCount(name: $0["name"], count: $0["count"]) }
    }

    /// Every tag with how many live items carry it and when one was last edited, for the Share Extension.
    public static func tagEntries(_ db: Database) throws -> [TagFile.Entry] {
        try Row.fetchAll(db, sql: """
            SELECT tag.value AS name, COUNT(*) AS count, MAX(item.updatedAt) AS used FROM item, json_each(item.meta, '$.tags') AS tag
            WHERE item.deletedAt IS NULL AND json_type(item.meta, '$.tags') = 'array' AND tag.type = 'text' AND tag.value != ''
            GROUP BY tag.value
            """).map { TagFile.Entry(name: $0["name"], count: $0["count"], lastUsed: $0["used"]) }
    }

    /// Live items carrying `tag`, newest edit first.
    public static func tagged(_ db: Database, _ tag: String) throws -> [Item] {
        try Item.filter(sql: """
            deletedAt IS NULL AND json_type(meta, '$.tags') = 'array'
            AND EXISTS (SELECT 1 FROM json_each(item.meta, '$.tags') WHERE value = ?)
            """, arguments: [tag]).order(sql: "updatedAt DESC").fetchAll(db)
    }

    public static func backlinks(_ db: Database, to id: String) throws -> [Item] {
        try Item.fetchAll(db, sql: "SELECT item.* FROM item JOIN link ON link.fromId = item.id WHERE link.toId = ? AND item.deletedAt IS NULL", arguments: [id])
    }

    public static func items(_ db: Database, ids: [String]) throws -> [Item] {
        try Item.fetchAll(db, keys: ids)
    }

    /// Items whose title or body holds `text`, title matches first, then newest. The palette shows 6; search screens
    /// ask for more. `sourceText` also looks in the text a post or image holds (`meta.text`).
    public static func search(_ db: Database, _ text: String, limit: Int = 6, sourceText: Bool = true) throws -> [Item] {
        let like = "%\(text)%"
        let source = sourceText ? "OR json_extract(meta, '$.text') LIKE ?" : ""
        return try Item.filter(sql: "deletedAt IS NULL AND (title LIKE ? OR body LIKE ? \(source)) AND kind != 'question' AND \(notScratchpad)", arguments: StatementArguments(Array(repeating: like, count: sourceText ? 3 : 2)))
            .order(sql: "title LIKE ? DESC, updatedAt DESC", arguments: [like]).limit(limit).fetchAll(db)
    }
}
