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

        // To do (Inbox) and the rest of the Matrix
        var t = ms - 60 * min
        func task(_ title: String, _ q: Quadrant, _ body: String = "", _ tg: [String] = [], inbox: Bool = false, done: Bool = false) -> Item {
            t -= min
            // Created oldest-first in listing order, so the Matrix (by createdAt) reads as written here.
            return add(Item(kind: .task, title: title, body: body, meta: tags(tg), quadrant: q, doneAt: done ? ms - 90 * min : nil,
                            inboxAt: inbox ? t : nil, createdAt: ms - 200 * min + Millis(items.count) * min))
        }
        let renew = task("Renew itizarsa.dev domain", .do, "Due today · Cloudflare", ["home"], inbox: true)
        let doc = task("Write the Nook data model doc", .do, "", ["nook"], inbox: true)
        _ = task("Pay electricity bill", .do, "Due today · ₹2,340", ["money"], inbox: true)
        let sketch = task("Sketch the ⌘⇧Space capture panel", .plan, "", ["nook"], inbox: true)
        _ = task("Ask landlord about water meter", .delegate, "Waiting since Fri", ["home"], inbox: true)
        _ = task("Fix Cloudflare Access JWT expiry", .do, "Done 09:12", ["nook"], done: true)
        for (title, body) in [("Alchemy stack for D1 + R2", "This week"), ("Set up SideStore 7-day refresh", "Thu"),
                              ("Read Effect RPC streaming notes", "This week"), ("Book dentist for January", "Next week")] {
            _ = task(title, .plan, body)
        }
        _ = task("Ask Amma for gas booking number", .delegate, "WhatsApp", ["home"])
        for (title, body) in [("Compare 4 note apps again", "Snoozed"), ("Re-theme Ghostty prompt", "Someday"),
                              ("Sort 2023 screenshots", "Low value"), ("Clean Downloads folder", "Low value")] {
            _ = task(title, .drop, body)
        }

        // Saved
        let durable = add(Item(kind: .link, title: "Rules of Durable Objects", body: "developers.cloudflare.com · from iPhone",
                               meta: ["url": .string("https://developers.cloudflare.com/durable-objects/best-practices/rules-of-durable-objects/"), "siteName": .string("developers.cloudflare.com"), "tags": .array([.string("nook")]),
                                      "image": .string("https://developers.cloudflare.com/durable-objects/best-practices/rules-of-durable-objects/og.png?v=238433fba2f60d80"),
                                      "description": .string("Design guidelines for building correct and effective Durable Objects applications, covering when and how to use them.")],
                               inboxAt: t - min, createdAt: t - min))
        let whiteboard = add(Item(kind: .image, title: "Whiteboard: inbox triage flow", body: "Photo · 2.4 MB · full copy",
                                  meta: ["mediaKey": .string("sample/whiteboard"), "mime": .string("image/jpeg"), "bytes": .number(2_400_000), "tags": .array([.string("nook")])],
                                  inboxAt: t - 2 * min, createdAt: t - 2 * min))
        _ = add(Item(kind: .video, title: "WWDC26: Fluid Navigation in SwiftUI", body: "Video · 24:10 · full copy",
                     meta: ["mediaKey": .string("sample/wwdc"), "mime": .string("video/mp4"), "bytes": .number(310_000_000), "durationMs": .number(1_450_000), "tags": .array([.string("swift")])],
                     inboxAt: t - 3 * min, createdAt: t - 3 * min))
        _ = add(Item(kind: .text, title: "“Ship the smallest thing that answers the question.”", body: "Captured via Claude MCP · 09:18",
                     meta: ["source": .string("Claude MCP"), "tags": .array([.string("notes")])], inboxAt: t - 4 * min, createdAt: t - 4 * min))

        // Library only
        _ = add(Item(kind: .image, title: "Electricity bill, December", body: "612 KB", meta: ["mediaKey": .string("sample/bill"), "mime": .string("image/jpeg"), "bytes": .number(612_000)], createdAt: t - 10 * min))
        _ = add(Item(kind: .link, title: "alchemy.run: Infrastructure as Effects", meta: ["url": .string("https://alchemy.run"), "siteName": .string("alchemy.run"), "tags": .array([.string("nook")]),
                                                                                   "image": .string("https://alchemy.run/og/index.webp")], createdAt: t - 11 * min))
        _ = add(Item(kind: .link, title: "Swift Testing: write and run tests", meta: ["url": .string("https://developer.apple.com/xcode/swift-testing/"), "siteName": .string("developer.apple.com"),
                                                                "tags": .array([.string("swift")]), "image": .string("https://developer.apple.com/tutorials/developer-og.jpg"),
                                                                "description": .string("Create and run tests for your Swift packages and Xcode projects.")], createdAt: t - 11 * min - 30_000))
        _ = add(Item(kind: .link, title: "SideStore: install guide", meta: ["url": .string("https://docs.sidestore.io"), "siteName": .string("docs.sidestore.io")], createdAt: t - 12 * min))
        _ = add(Item(kind: .text, title: "Ledger migration notes from Claude",
                     body: "Import March before renaming the columns, then check the totals against the bank CSV.", meta: ["source": .string("Terminal")], createdAt: t - 13 * min))

        // Notes: ids first, so bodies can mention each other and the day note.
        let modelID = newID(), ledgerID = newID(), captureID = newID(), dayNoteID = newID()
        _ = add(Item(id: modelID, kind: .note, title: "Nook data model",
                             body: """
                             Every record in Nook — task, link, note, or day — lives in a single Item table in D1. Markdown bodies stay plain text and index @mentions on save so backlinks resolve locally without folders.

                             ## Storage & sync
                             Review @[Rules of Durable Objects](nook://item/\(durable.id)) before deciding whether the MCP server stays stateless on Workers or holds per-user SQLite state.

                             Pair @[Write the Nook data model doc](nook://item/\(doc.id)) with the 11:00 block on @[today](nook://item/\(dayNoteID)) and verify R2 keys against @[Ledger March import](nook://item/\(ledgerID)) so attachments share one bucket prefix.

                             ## Open decisions
                             - [x] Keep items.body_md as canonical markdown source in D1
                             - [ ] Index @mention edges transactionally on every note save
                             - [ ] Add offline queue tests before enabling iOS background sync
                             """,
                             createdAt: ms - 30 * 24 * 60 * min, updatedAt: ms - 24 * min))
        let day = 24 * 60 * min
        _ = add(Item(id: ledgerID, kind: .note, title: "Ledger March import",
                     body: """
                     Verify HDFC CSV column renames before running the D1 migration on prod.

                     ### Steps
                     1. Export March from netbanking
                     2. Rename the columns
                       - Date → postedAt
                       - Narration → memo
                     3. Run the import, see [the D1 docs](https://developers.cloudflare.com/d1/) or https://github.com/itizarsa/ledger

                     - [x] Back up the prod database
                     - [ ] Check totals against the bank CSV
                       - [ ] Savings account
                       - [x] Credit card

                         wrangler d1 export ledger --remote --output march.sql

                     Board from the planning call: @[Whiteboard: inbox triage flow](nook://item/\(whiteboard.id))
                     """,
                     meta: tags(["finance", "nook"]), createdAt: ms - 20 * day, updatedAt: ms - day))
        _ = add(Item(id: captureID, kind: .note, title: "Capture panel ergonomics",
                     body: "Global ⌘⇧Space capsule with live destination pill on the trailing edge. Route pasted URLs straight into the Item schema from @[Nook data model](nook://item/\(modelID)).",
                     createdAt: ms - 20 * day, updatedAt: ms - 3 * day))
        _ = add(Item(kind: .note, title: "Cloudflare MCP notes", body: "Stateless tool calls over SSE; keep auth tokens in Access service headers.",
                     createdAt: ms - 20 * day, updatedAt: ms - 7 * day))

        let dayNote = add(Item(id: dayNoteID, kind: .note, title: "Day note",
                               body: "Ship @[Write the Nook data model doc](nook://item/\(doc.id)) before lunch, then verify @[Ledger March import](nook://item/\(ledgerID)) column renames.\n\nRead @[Rules of Durable Objects](nook://item/\(durable.id)) before deciding whether MCP stays stateless on Workers.\n\nCheck @[Whiteboard: inbox triage flow](nook://item/\(whiteboard.id)) for swipe ergonomics, and keep @[Nook data model](nook://item/\(modelID)) open.",
                               meta: ["day": .string(today)], createdAt: ms - 3 * 60 * min))

        let blocks: [Block] = [
            Block(date: today, startMin: 510, endMin: 570, title: "Review PRs & triage"),
            Block(date: today, startMin: 585, endMin: 615, title: "Daily sync"),
            Block(date: today, startMin: 660, endMin: 750, itemId: doc.id, title: "Write the Nook data model doc"),
            Block(date: today, startMin: 780, endMin: 825, title: "Lunch & walk"),
            Block(date: today, startMin: 870, endMin: 900, itemId: renew.id, title: "Renew itizarsa.dev domain"),
            Block(date: today, startMin: 960, endMin: 1020, itemId: sketch.id, title: "Sketch ⌘⇧Space capture panel"),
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
            // Mention edges, as the server indexes them from the bodies.
            for (from, to) in [(dayNote.id, doc.id), (dayNote.id, ledgerID), (dayNote.id, durable.id), (dayNote.id, whiteboard.id), (dayNote.id, modelID),
                               (modelID, durable.id), (modelID, doc.id), (modelID, dayNoteID), (modelID, ledgerID), (captureID, modelID)] {
                try MentionLink(fromId: from, toId: to).save(db)
            }
        }
    }

    /// Shares as the Share Extension leaves them: a link with a note, some text, a 1×1 PNG, and a link sent to Do.
    public static func captures(into captures: PendingCaptures) throws {
        try captures.add(PendingCapture(kind: .link, title: "Swift Testing", url: "https://developer.apple.com/xcode/swift-testing/", note: "Read before the NookKit tests"))
        try captures.add(PendingCapture(kind: .text, text: "Shared quote\nfrom a book"))
        let png = FileManager.default.temporaryDirectory.appendingPathComponent("\(newID()).png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!.write(to: png)
        try captures.add(PendingCapture(kind: .image, title: "Shared photo", mime: "image/png"), media: png)
        try captures.add(PendingCapture(kind: .link, title: "Swift Charts", url: "https://developer.apple.com/documentation/charts", note: "For the weekly review",
                                        task: .init(title: "Try Swift Charts", destination: .do)))
        let note = PendingCapture.TaskTarget(title: "Shared reading list", destination: .note)
        try captures.add(PendingCapture(kind: .text, text: "Start with the concurrency chapter", task: note))
        try captures.add(PendingCapture(kind: .link, title: "Swift Book", url: "https://docs.swift.org/swift-book/", task: note))
    }
}
