import Foundation
import GRDB
import Testing
@testable import NookKit

struct EditingTests {
    @Test func restoreUndoesSoftDeletes() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let item = try store.capture("Buy milk")
        try store.delete(item.id)
        #expect(try db.writer.read(Queries.inbox).saved.isEmpty)
        try store.restore(item.id)
        #expect(try store.item(item.id)?.deletedAt == nil)
        #expect(try db.writer.read(Queries.inbox).saved.map(\.id) == [item.id], "restored rows come back where they were")

        let a = try store.addTask(title: "A", quadrant: .do)
        let b = try store.addTask(title: "B", quadrant: .plan)
        try store.toggleDone(a.id)
        try store.toggleDone(b.id)
        let cleared = try store.clearCompleted()
        #expect(Set(cleared) == [a.id, b.id])
        for id in cleared { try store.restore(id) }
        #expect(try db.writer.read(Queries.completed).count == 2, "Undo brings every cleared task back")
    }

    @MainActor @Test func modelUndoesTheLastDelete() throws {
        let db = try AppDatabase.inMemory()
        let model = NookModel(db: db, settings: SyncSettings(secrets: MemoryStore(), defaults: UserDefaults(suiteName: "nook.test.undo")!), networking: false)
        let item = try model.store.capture("Gone")
        model.delete(item.id)
        #expect(model.canUndoDelete)
        model.undoDelete()
        #expect(!model.canUndoDelete)
        #expect(try model.store.item(item.id)?.deletedAt == nil)
    }

    @Test func tagsParseOutOfCapturedText() throws {
        #expect(Tags.parse("Call mum #home #Family") == ("Call mum", ["home", "Family"]))
        #expect(Tags.parse("Fix #42 then #ship-it") == ("Fix #42 then", ["ship-it"]), "a bare number is not a tag")
        #expect(Tags.parse("#idea").title == "#idea", "only tags keeps the text")
        #expect(Tags.parse("https://x.com/a#frag").tags.isEmpty)
        #expect(Tags.parse("a #x b #x") == ("a b", ["x"]))

        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let note = try store.capture("Read later #books")
        #expect(note.title == "Read later" && note.tags == ["books"])
        let task = try store.addTask(title: "Ship it #work", quadrant: .do)
        #expect(task.title == "Ship it" && task.tags == ["work"])
        let filed = try store.captureNote("Recipe #food\nFlour, eggs #notatag-in-body")
        #expect(filed.title == "Recipe" && filed.tags == ["food"] && filed.body.contains("#notatag"))
    }

    @Test func setTagsCleansAndClears() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let item = try store.capture("Thing")
        try store.setTags(item.id, ["#work", " home ", "Work", ""])
        #expect(try store.item(item.id)?.tags == ["work", "home"])
        try store.setTags(item.id, [])
        #expect(try store.item(item.id)?.meta["tags"] == nil, "no tags drops the key")
    }

    @Test func titleOnlyBlocks() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let block = try store.addBlock(title: " Lunch ", date: "2027-01-04", start: 12 * 60, minutes: 45)
        #expect(block.itemId == nil && block.title == "Lunch" && block.endMin == 12 * 60 + 45)
        try store.editBlock(block.id, title: "Long lunch", minutes: 90)
        var blocks = try db.writer.read { try Queries.blocks($0, date: "2027-01-04") }
        #expect(blocks.map(\.title) == ["Long lunch"] && blocks.first?.endMin == 13 * 60 + 30)
        #expect(try store.addBlock(title: "", date: "2027-01-04", start: 23 * 60 + 50).endMin == 24 * 60, "clamped to the day")
        try store.deleteBlock(block.id)
        blocks = try db.writer.read { try Queries.blocks($0, date: "2027-01-04") }
        #expect(blocks.map(\.title) == ["Block"])
        #expect(try store.pendingCount() > 0, "blocks sync")
    }

    @Test func searchLimit() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        for i in 0..<10 { try store.capture("Match \(i)") }
        #expect(try db.writer.read { try Queries.search($0, "Match") }.count == 6, "the palette's default")
        #expect(try db.writer.read { try Queries.search($0, "Match", limit: 50) }.count == 10)
    }

    @Test func linkURLAndPreviewRefresh() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        var link = try store.capture("https://a.com/x")
        link.meta["previewAt"] = .number(1)
        link.meta["image"] = .string("https://a.com/i.png")
        try store.save(link)
        try store.refreshPreview(link.id)
        #expect(try store.item(link.id)?.meta["previewAt"] == nil && store.item(link.id)?.meta["image"] != nil)
        try store.setURL(link.id, "https://b.org/y")
        let moved = try #require(try store.item(link.id))
        #expect(moved.url == "https://b.org/y" && moved.title == "https://b.org/y" && moved.meta["image"] == nil)
        #expect(moved.meta["siteName"]?.stringValue == "b.org")
    }
}
