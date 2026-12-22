import Foundation
import GRDB

/// The prototype's synthetic dataset, for debug builds and tests. Never synced: rows are not queued.
public enum SampleData {
    public static func isEmpty(_ db: AppDatabase) throws -> Bool {
        try db.writer.read { try Item.fetchCount($0) == 0 }
    }

    public static func load(into appDB: AppDatabase, now: Date = Date(), calendar: Calendar = .current) throws {
        let ms = Millis(now.timeIntervalSince1970 * 1000)
        let min: Millis = 60_000
        let today = dayString(now, calendar: calendar)
        func tags(_ t: [String]) -> JSONObject { t.isEmpty ? [:] : ["tags": .array(t.map(JSONValue.string))] }

        var items: [Item] = []
        func add(_ item: Item) -> Item { items.append(item); return item }

        // Needs you
        let q1 = add(Item(kind: .question, title: "Migrate the ledger categories table before or after the March import?",
                          meta: question(agent: "claude · devbox", choices: ["Before", "After", "Skip this month"],
                                         context: "The import script reads the old column names. Migrating first means updating 2 queries in import.ts; migrating after leaves March rows to backfill."),
                          inboxAt: ms - 4 * min, createdAt: ms - 4 * min))
        _ = add(Item(kind: .question, title: "Mount the MCP server at /mcp or /agent/mcp on the Worker?",
                     meta: question(agent: "codex · nook", choices: ["/mcp", "/agent/mcp"],
                                    context: "Both work with Alchemy routes. /mcp is shorter to paste into agent configs."),
                     inboxAt: ms - 12 * min, createdAt: ms - 12 * min))

        // To do (Inbox) and the rest of the Matrix
        var t = ms - 60 * min
        func task(_ title: String, _ q: Quadrant, _ body: String = "", _ tg: [String] = [], inbox: Bool = false) -> Item {
            t -= min
            return add(Item(kind: .task, title: title, body: body, meta: tags(tg), quadrant: q, inboxAt: inbox ? t : nil, createdAt: t))
        }
        let renew = task("Renew itizarsa.dev domain", .do, "Due today · Cloudflare", ["home"], inbox: true)
        let doc = task("Write the Nook data model doc", .do, "Blocked 11:00–12:30", ["nook"], inbox: true)
        _ = task("Pay electricity bill", .do, "Due today · ₹2,340", ["money"], inbox: true)
        let sketch = task("Sketch the ⌘⇧Space capture panel", .plan, "This week", ["nook"], inbox: true)
        _ = task("Ask the landlord about the water meter", .delegate, "Waiting since Fri", ["home"], inbox: true)
        for title in ["Set up SideStore on iPhone", "Alchemy stack for D1 + R2", "Read Effect UI notes", "Book dentist for January"] { _ = task(title, .plan) }
        _ = task("Ask Amma for the gas booking number", .delegate)
        for title in ["Sort 2023 screenshots", "Re-theme the terminal", "Compare 4 note apps again", "Clean the Downloads folder"] { _ = task(title, .drop) }

        // Saved
        let durable = add(Item(kind: .link, title: "Rules of Durable Objects", body: "developers.cloudflare.com · saved from iPhone",
                               meta: ["url": .string("https://developers.cloudflare.com/durable-objects/best-practices/rules-of-durable-objects/"), "siteName": .string("developers.cloudflare.com"), "tags": .array([.string("nook")])],
                               inboxAt: t - min, createdAt: t - min))
        _ = add(Item(kind: .image, title: "Whiteboard: inbox flow", body: "Image · 2.4 MB · full copy",
                     meta: ["mediaKey": .string("sample/whiteboard"), "mime": .string("image/jpeg"), "bytes": .number(2_400_000), "tags": .array([.string("nook")])],
                     inboxAt: t - 2 * min, createdAt: t - 2 * min))
        _ = add(Item(kind: .video, title: "WWDC26: What's new in SwiftUI", body: "Video · 24:10 · full copy",
                     meta: ["mediaKey": .string("sample/wwdc"), "mime": .string("video/mp4"), "bytes": .number(310_000_000), "durationMs": .number(1_450_000), "tags": .array([.string("swift")])],
                     inboxAt: t - 3 * min, createdAt: t - 3 * min))
        _ = add(Item(kind: .text, title: "“Ship the smallest thing that answers the question.”", body: "Text · from Slack",
                     meta: ["source": .string("Slack")], inboxAt: t - 4 * min, createdAt: t - 4 * min))

        // Library only
        _ = add(Item(kind: .image, title: "Electricity bill, December", body: "612 KB", meta: ["mediaKey": .string("sample/bill"), "mime": .string("image/jpeg"), "bytes": .number(612_000)], createdAt: t - 10 * min))
        _ = add(Item(kind: .link, title: "alchemy.run: Infrastructure as Effects", meta: ["url": .string("https://alchemy.run"), "siteName": .string("alchemy.run")], createdAt: t - 11 * min))
        _ = add(Item(kind: .link, title: "SideStore: install guide", meta: ["url": .string("https://docs.sidestore.io"), "siteName": .string("docs.sidestore.io")], createdAt: t - 12 * min))
        _ = add(Item(kind: .text, title: "Ledger migration notes from Claude", meta: ["source": .string("Terminal")], createdAt: t - 13 * min))

        // Answered
        _ = add(Item(kind: .question, title: "Run the D1 migration on prod now?",
                     meta: question(agent: "claude · devbox", choices: ["Now", "Not yet"], recommended: 1, answer: .init(choice: 1, at: ms - 90 * min)),
                     inboxAt: ms - 120 * min, createdAt: ms - 120 * min))
        _ = add(Item(kind: .question, title: "Use GRDB or raw SQLite in the Swift package?",
                     meta: question(agent: "codex · nook", choices: ["GRDB", "Raw SQLite"], answer: .init(choice: 0, at: ms - 26 * 60 * min)),
                     inboxAt: ms - 27 * 60 * min, createdAt: ms - 27 * 60 * min))

        // Notes
        let model = add(Item(kind: .note, title: "Nook data model",
                             body: "Everything is an **Item**: note, task, link, image, video, text or question. Each has a title, a body and a JSON meta field.\n\nMentions live in a **Link** table, so backlinks are a single query. A **Day** is a note for a date whose time blocks point at items, like @[Write the Nook data model doc](nook://item/\(doc.id)).\n\nAgent questions are items too, which is why they sit in the Inbox with everything else.",
                             createdAt: ms - 30 * min))
        _ = add(Item(kind: .note, title: "Ledger: March import", body: "Column renames to check before the import runs.", createdAt: ms - 24 * 60 * min, updatedAt: ms - 24 * 60 * min))
        _ = add(Item(kind: .note, title: "SideStore setup", body: "Pairing file, refresh every 7 days.", createdAt: ms - 48 * 60 * min, updatedAt: ms - 48 * 60 * min))
        _ = add(Item(kind: .note, title: "Gift ideas", body: "Amma: the brass lamp from the market.", createdAt: ms - 10 * 24 * 60 * min, updatedAt: ms - 10 * 24 * 60 * min))
        _ = model

        let dayNote = add(Item(kind: .note, title: "Day note",
                               body: "Ship the @[Nook data model doc](nook://item/\(doc.id)) before lunch, then answer @[claude · devbox](nook://item/\(q1.id)) on the ledger migration.\n\nRead @[Rules of Durable Objects](nook://item/\(durable.id)) before deciding on the MCP wait.",
                               meta: ["day": .string(today)], createdAt: ms - 3 * 60 * min))

        let blocks: [Block] = [
            Block(date: today, startMin: 510, endMin: 570, itemId: q1.id, title: "Answer agents, review PRs"),
            Block(date: today, startMin: 585, endMin: 630, title: "Standup"),
            Block(date: today, startMin: 660, endMin: 750, itemId: doc.id, title: "Write the Nook data model doc"),
            Block(date: today, startMin: 780, endMin: 825, title: "Lunch"),
            Block(date: today, startMin: 870, endMin: 900, itemId: renew.id, title: "Renew itizarsa.dev"),
            Block(date: today, startMin: 960, endMin: 1020, itemId: sketch.id, title: "Sketch capture panel"),
        ]
        // Markers on a few other days of the week, as in the prototype's strip.
        var others: [Block] = []
        for offset in [-1, 1, 4] {
            if let d = calendar.date(byAdding: .day, value: offset, to: now) {
                others.append(Block(date: dayString(d, calendar: calendar), startMin: 600, endMin: 660, title: "Focus"))
            }
        }

        let allItems = items, allBlocks = blocks + others
        try appDB.writer.write { db in
            for item in allItems { try item.save(db) }
            for b in allBlocks { try b.save(db) }
            try MentionLink(fromId: dayNote.id, toId: doc.id).save(db)
            try MentionLink(fromId: dayNote.id, toId: q1.id).save(db)
            try MentionLink(fromId: dayNote.id, toId: durable.id).save(db)
            try MentionLink(fromId: model.id, toId: doc.id).save(db)
        }
    }

    static func question(agent: String, choices: [String], recommended: Int = 0, context: String? = nil, answer: QuestionMeta.Answer? = nil) -> JSONObject {
        var meta = JSONObject()
        meta.merge(QuestionMeta(agent: agent, choices: choices, recommended: recommended, context: context, answer: answer))
        return meta
    }
}
