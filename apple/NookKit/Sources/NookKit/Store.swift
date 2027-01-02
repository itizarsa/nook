import Foundation
import GRDB

/// Local writes. Every write bumps `updatedAt` and queues the row for sync.
public struct Store: Sendable {
    public let db: AppDatabase
    public init(_ db: AppDatabase) { self.db = db }

    @discardableResult
    public func save(_ item: Item) throws -> Item {
        var item = item
        item.updatedAt = max(nowMillis(), item.updatedAt + 1)
        try db.writer.write { [item] db in
            try item.save(db)
            try Pending(entity: .item, id: item.id, payload: nil, queuedAt: item.updatedAt).save(db)
            // The server derives links from the body on push; index them now so backlinks show offline.
            let toIds = item.deletedAt == nil ? Mentions.ids(in: item.body).filter { $0 != item.id } : []
            try MentionLink.filter(Column("fromId") == item.id && !toIds.contains(Column("toId"))).deleteAll(db)
            for to in toIds where try !MentionLink.exists(db, key: ["fromId": item.id, "toId": to]) {
                try MentionLink(fromId: item.id, toId: to).insert(db)
            }
        }
        return item
    }

    @discardableResult
    public func save(_ block: Block) throws -> Block {
        var block = block
        block.updatedAt = max(nowMillis(), block.updatedAt + 1)
        try db.writer.write { [block] db in
            try block.save(db)
            try Pending(entity: .block, id: block.id, payload: nil, queuedAt: block.updatedAt).save(db)
        }
        return block
    }

    public func item(_ id: String) throws -> Item? {
        try db.writer.read { try Item.fetchOne($0, key: id) }
    }

    /// Captures text into the Inbox: a link if it looks like a URL, else a note; or a task in Do. `#tag` words
    /// leave the title for `meta.tags`.
    @discardableResult
    public func capture(_ text: String, asTask: Bool = false, quadrant: Quadrant = .do, tags extra: [String] = []) throws -> Item {
        let (text, body, tags) = Self.typed(text)
        let now = nowMillis()
        var item: Item
        if asTask {
            item = Item(kind: .task, title: text, body: body, quadrant: quadrant, inboxAt: now, createdAt: now)
        } else if let url = URL(string: text), let scheme = url.scheme, ["http", "https"].contains(scheme) {
            let link = LinkCleaner.clean(text)
            item = Item(kind: .link, title: link, body: body, meta: ["url": .string(link), "siteName": .string(url.host() ?? "")], inboxAt: now, createdAt: now)
        } else {
            item = Item(kind: .note, title: text, body: body, inboxAt: now, createdAt: now)
        }
        item.tags = Tags.clean(tags + extra)
        return try save(item)
    }

    /// Saves an Inbox task in `quadrant`. `today` (the capture's moment) also blocks the next free half hour on
    /// that day's plan, as the Today pill does.
    @discardableResult
    public func addTask(id: String = newID(), title: String, body: String = "", quadrant: Quadrant, tags extra: [String] = [], createdAt: Millis = nowMillis(),
                        today: Date? = nil, calendar: Calendar = .current) throws -> Item {
        let (title, tags) = Tags.parse(title.trimmingCharacters(in: .whitespacesAndNewlines))
        var task = Item(id: id, kind: .task, title: title, body: body, quadrant: quadrant, inboxAt: nowMillis(), createdAt: createdAt)
        task.tags = Tags.clean(tags + extra)
        let item = try save(task)
        if let today { try blockNextHalfHour(item, at: today, calendar: calendar) }
        return item
    }

    /// A 30-minute block for `item` at the first free half hour from `now`, if one is left today.
    func blockNextHalfHour(_ item: Item, at now: Date, calendar: Calendar) throws {
        let date = dayString(now, calendar: calendar)
        let taken = try db.writer.read { try Queries.blocks($0, date: date) }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        guard let start = Block.freeStart(in: taken, from: (c.hour ?? 9) * 60 + (c.minute ?? 0)) else { return }
        try save(Block(date: date, startMin: start, endMin: start + 30, itemId: item.id, title: item.title))
    }

    /// Edits an item's title and body (for link, image and video items the body is the note).
    public func edit(_ id: String, title: String, body: String) throws {
        guard var item = try self.item(id) else { return }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, item.title != title || item.body != body else { return }
        item.title = title
        item.body = body
        try save(item)
    }

    /// Files an item out of the Inbox; it stays in the Library, Notes or Matrix.
    public func file(_ id: String) throws {
        guard var item = try self.item(id), item.inboxAt != nil else { return }
        item.inboxAt = nil
        try save(item)
    }

    /// Puts a filed item back in the Inbox at `inboxAt`, where it was before, the move-out's Undo.
    public func unfile(_ id: String, inboxAt: Millis) throws {
        guard var item = try self.item(id), item.inboxAt == nil else { return }
        item.inboxAt = inboxAt
        try save(item)
    }

    /// Soft-deletes an item so the delete syncs.
    public func delete(_ id: String) throws {
        guard var item = try self.item(id), item.deletedAt == nil else { return }
        item.deletedAt = nowMillis()
        try save(item)
    }

    /// Brings back a soft-deleted item, the toast's Undo.
    public func restore(_ id: String) throws {
        guard var item = try self.item(id), item.deletedAt != nil else { return }
        item.deletedAt = nil
        try save(item)
    }

    /// Soft-deletes every done task (only those in the Inbox when `inboxOnly`), the Completed section's Clear.
    /// Returns the ids it deleted, for Undo.
    @discardableResult
    public func clearCompleted(inboxOnly: Bool = false) throws -> [String] {
        var done = try db.writer.read { try Queries.completed($0) }
        if inboxOnly { done = done.filter { $0.inboxAt != nil } }
        for item in done { try delete(item.id) }
        return done.map(\.id)
    }

    /// Replaces an item's `meta.tags`; an empty list removes the key.
    public func setTags(_ id: String, _ tags: [String]) throws {
        guard var item = try self.item(id) else { return }
        let tags = Tags.clean(tags)
        guard item.tags != tags else { return }
        item.tags = tags
        try save(item)
    }

    /// Points a link at a new URL and drops the old preview, so the server fetches the page again (docs/api.md).
    public func setURL(_ id: String, _ url: String) throws {
        let url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var item = try self.item(id), item.kind == .link, !url.isEmpty, item.url != url else { return }
        for key in ["previewAt", "description", "image", "siteName", "author", "handle", "text", "textState", "snapshotKey"] { item.meta[key] = nil }
        if item.title == item.url { item.title = url }
        item.meta["url"] = .string(url)
        if let host = URL(string: url)?.host() { item.meta["siteName"] = .string(host) }
        try save(item)
    }

    /// Writes a link without `meta.previewAt`, so the server fetches its preview again on the next push.
    public func refreshPreview(_ id: String) throws {
        guard var item = try self.item(id), item.kind == .link else { return }
        item.meta["previewAt"] = nil
        try save(item)
    }

    /// Moves a Library text entry to Notes (kind `note`) or a note to the Library (kind `text`), keeping title,
    /// body and meta. Day notes and other kinds stay put.
    public func move(_ id: String, to kind: Kind) throws {
        guard var item = try self.item(id), item.canMove(to: kind) else { return }
        item.kind = kind
        try save(item)
    }

    public func toggleDone(_ id: String) throws {
        guard var item = try self.item(id) else { return }
        item.doneAt = item.doneAt == nil ? nowMillis() : nil
        try save(item)
    }

    public func setQuadrant(_ id: String, _ quadrant: Quadrant) throws {
        guard var item = try self.item(id), item.kind == .task, item.quadrant != quadrant else { return }
        item.quadrant = quadrant
        try save(item)
    }

    /// Writes the note for `date` ("yyyy-MM-dd"), creating it on first write.
    public func setDayNote(_ date: String, body: String) throws {
        let existing = try db.writer.read { try Queries.dayNote($0, date: date) }
        if var note = existing {
            guard note.body != body else { return }
            note.body = body
            try save(note)
        } else if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try save(Item(kind: .note, title: "Day note", body: body, meta: ["day": .string(date)]))
        }
    }

    /// Writes the Scratchpad's text, making the Scratchpad note on its first write.
    @discardableResult
    public func setScratchpad(_ body: String) throws -> Item? {
        if var pad = try db.writer.read({ try Queries.scratchpad($0) }) {
            guard pad.body != body else { return pad }
            pad.body = body
            return try save(pad)
        }
        guard !body.isEmpty else { return nil }
        return try save(Item(kind: .note, title: "Scratchpad", body: body, meta: ["scratchpad": .bool(true)]))
    }

    /// Files the Scratchpad's text as a note in Notes (first line the title) and clears the pad. Nil when it's empty.
    @discardableResult
    public func moveScratchpadToNotes() throws -> Item? {
        guard let pad = try db.writer.read({ try Queries.scratchpad($0) }),
              !pad.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let note = try captureNote(pad.body)
        try setScratchpad("")
        return note
    }

    /// Files typed text straight into Notes (not the Inbox): the first line is the title, the rest the body.
    @discardableResult
    public func captureNote(_ text: String, tags extra: [String] = []) throws -> Item {
        let (title, body, tags) = Self.typed(text)
        var note = Item(kind: .note, title: title, body: body)
        note.tags = Tags.clean(tags + extra)
        return try save(note)
    }

    /// Typed text as an item's parts: the first line is the title, with its `#tag` words taken out as tags; the rest
    /// is the body.
    static func typed(_ text: String) -> (title: String, body: String, tags: [String]) {
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let (title, tags) = Tags.parse(lines.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "")
        return (title, lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : "", tags)
    }

    /// A blank note outside the Inbox, for the Notes screen's New Note button.
    @discardableResult
    public func addNote(title: String) throws -> Item {
        try save(Item(kind: .note, title: title))
    }

    /// Puts an item on the plan at `start` for `minutes`, replacing the blocks it had; nil just clears them.
    public func schedule(_ id: String, at start: Date?, minutes: Int = 30, calendar: Calendar = .current) throws {
        guard let item = try item(id) else { return }
        let old = try db.writer.read { try Block.filter(sql: "deletedAt IS NULL AND itemId = ?", arguments: [id]).fetchAll($0) }
        for var b in old {
            b.deletedAt = nowMillis()
            try save(b)
        }
        guard let start else { return }
        let c = calendar.dateComponents([.hour, .minute], from: start)
        let from = (c.hour ?? 9) * 60 + (c.minute ?? 0)
        try save(Block(date: dayString(start, calendar: calendar), startMin: from, endMin: min(from + minutes, 24 * 60),
                       itemId: id, title: item.title))
    }

    /// A title-only block (no item) on `date` ("yyyy-MM-dd") from `start` (minutes after midnight).
    @discardableResult
    public func addBlock(title: String, date: String, start: Int, minutes: Int = 30) throws -> Block {
        let start = max(0, min(start, 24 * 60 - 15))
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return try save(Block(date: date, startMin: start, endMin: min(start + max(minutes, 5), 24 * 60), title: title.isEmpty ? "Block" : title))
    }

    /// Renames a block and sets its length; a task's block keeps the task's title.
    public func editBlock(_ id: String, title: String? = nil, minutes: Int? = nil) throws {
        guard var block = try db.writer.read({ try Block.fetchOne($0, key: id) }), block.deletedAt == nil else { return }
        let old = block
        if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, block.itemId == nil { block.title = title }
        if let minutes { block.endMin = min(block.startMin + max(minutes, 5), 24 * 60) }
        guard block != old else { return }
        try save(block)
    }

    public func deleteBlock(_ id: String) throws {
        guard var block = try db.writer.read({ try Block.fetchOne($0, key: id) }), block.deletedAt == nil else { return }
        block.deletedAt = nowMillis()
        try save(block)
    }

    public func pendingCount() throws -> Int {
        try db.writer.read { try Pending.fetchCount($0) }
    }
}

extension Block {
    /// The first half-hour mark from `from` (minutes after midnight) with `minutes` free of `taken`; nil when the day has none.
    public static func freeStart(in taken: [Block], from: Int, minutes: Int = 30) -> Int? {
        var start = (from + 29) / 30 * 30
        while let clash = taken.first(where: { $0.startMin < start + minutes && $0.endMin > start }) { start = (clash.endMin + 29) / 30 * 30 }
        return start + minutes <= 24 * 60 ? start : nil
    }
}
