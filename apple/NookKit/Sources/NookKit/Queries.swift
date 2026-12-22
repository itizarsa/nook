import Foundation
import GRDB

/// The Inbox, grouped as in PRODUCT.md.
public struct Inbox: Equatable, Sendable {
    public var needsYou: [Item] = []
    public var todo: [Item] = []
    public var saved: [Item] = []
    public var answered: [Item] = []

    public init() {}

    /// Open Do tasks, the "N tasks to do today" number.
    public var doOpen: Int { todo.filter { $0.quadrant == .do && !$0.isDone }.count }
    /// Items still waiting in the Inbox (the sidebar count).
    public var openCount: Int { needsYou.count + todo.filter { !$0.isDone }.count + saved.count }
}

public enum Queries {
    static let savedKinds: Set<Kind> = [.note, .link, .image, .video, .text]

    public static func inbox(_ db: Database) throws -> Inbox {
        let rows = try Item
            .filter(sql: "deletedAt IS NULL AND (inboxAt IS NOT NULL OR kind = 'question')")
            .order(sql: "inboxAt DESC, createdAt DESC")
            .fetchAll(db)
        var inbox = Inbox()
        for item in rows {
            switch item.kind {
            case .question:
                if item.question?.answer != nil { inbox.answered.append(item) }
                else if item.inboxAt != nil { inbox.needsYou.append(item) }
            case .task:
                if item.inboxAt != nil { inbox.todo.append(item) }
            default:
                if item.inboxAt != nil, item.day == nil { inbox.saved.append(item) }
            }
        }
        inbox.needsYou.sort { $0.createdAt > $1.createdAt }
        inbox.answered.sort { ($0.question?.answer?.at ?? 0) > ($1.question?.answer?.at ?? 0) }
        inbox.answered = Array(inbox.answered.prefix(20))
        return inbox
    }

    /// Tasks by quadrant, open first.
    public static func matrix(_ db: Database) throws -> [Quadrant: [Item]] {
        let tasks = try Item
            .filter(sql: "deletedAt IS NULL AND kind = 'task' AND quadrant IS NOT NULL")
            .order(sql: "doneAt IS NOT NULL, createdAt")
            .fetchAll(db)
        var out: [Quadrant: [Item]] = [:]
        for q in Quadrant.allCases { out[q] = [] }
        for t in tasks { if let q = t.quadrant { out[q, default: []].append(t) } }
        return out
    }

    public static func blocks(_ db: Database, date: String) throws -> [Block] {
        try Block.filter(sql: "deletedAt IS NULL AND date = ?", arguments: [date]).order(sql: "startMin").fetchAll(db)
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

    public static func notes(_ db: Database) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind = 'note' AND json_extract(meta, '$.day') IS NULL").order(sql: "updatedAt DESC").fetchAll(db)
    }

    public static func library(_ db: Database) throws -> [Item] {
        try Item.filter(sql: "deletedAt IS NULL AND kind IN ('link','image','video','text')").order(sql: "createdAt DESC").fetchAll(db)
    }

    public static func backlinks(_ db: Database, to id: String) throws -> [Item] {
        try Item.fetchAll(db, sql: "SELECT item.* FROM item JOIN link ON link.fromId = item.id WHERE link.toId = ? AND item.deletedAt IS NULL", arguments: [id])
    }

    public static func items(_ db: Database, ids: [String]) throws -> [Item] {
        try Item.fetchAll(db, keys: ids)
    }

    public static func search(_ db: Database, _ text: String, limit: Int = 6) throws -> [Item] {
        let like = "%\(text)%"
        return try Item.filter(sql: "deletedAt IS NULL AND (title LIKE ? OR body LIKE ?) AND kind != 'question'", arguments: [like, like])
            .order(sql: "updatedAt DESC").limit(limit).fetchAll(db)
    }
}
