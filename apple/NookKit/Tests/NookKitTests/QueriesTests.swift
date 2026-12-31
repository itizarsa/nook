import Foundation
import GRDB
import Testing
@testable import NookKit

struct QueriesTests {
    @Test func sampleInboxGroups() throws {
        let db = try AppDatabase.inMemory()
        try SampleData.load(into: db)
        let inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.todo.count == 5)
        #expect(inbox.saved.count == 4)
        #expect(inbox.doOpen == 3)
        #expect(inbox.openCount == 9)
        // Day notes and library-only rows stay out of the Inbox.
        #expect(!inbox.saved.contains { $0.day != nil })
        #expect(try Store(db).pendingCount() == 0)
    }

    @Test func dayNoteIsCreatedOnFirstWriteThenEdited() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        try store.setDayNote("2027-01-04", body: "  ")
        #expect(try db.writer.read { try Queries.dayNote($0, date: "2027-01-04") } == nil, "a blank first write makes no note")
        try store.setDayNote("2027-01-04", body: "Dentist at 10")
        let note = try #require(try db.writer.read { try Queries.dayNote($0, date: "2027-01-04") })
        #expect(note.body == "Dentist at 10" && note.day == "2027-01-04")
        try store.setDayNote("2027-01-04", body: "")
        #expect(try store.item(note.id)?.body == "", "an existing note can be cleared")
        #expect(try db.writer.read(Queries.notes).isEmpty, "day notes stay out of Notes")
    }

    @Test func taskOnALaterDayBlocksFromNine() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let nine = cal.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 9))!
        let task = try store.addTask(title: "Renew passport", quadrant: .plan, today: nine, calendar: cal)
        let blocks = try db.writer.read { try Queries.blocks($0, date: "2027-01-05") }
        #expect(blocks.count == 1 && blocks[0].startMin == 540 && blocks[0].itemId == task.id)
    }

    @Test func tagsCountLiveItemsAndFilter() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let a = try store.addNote(title: "A")
        let b = try store.addTask(title: "B", quadrant: .do)
        let c = try store.addNote(title: "C")
        try store.setTags(a.id, ["java", "git"])
        try store.setTags(b.id, ["java"])
        try store.setTags(c.id, ["Kubernetes"])
        try store.delete(c.id)
        #expect(try db.writer.read(Queries.tags) == [TagCount(name: "git", count: 1), TagCount(name: "java", count: 2)])
        #expect(Set(try db.writer.read { try Queries.tagged($0, "java") }.map(\.id)) == [a.id, b.id])
        #expect(try db.writer.read { try Queries.tagged($0, "Kubernetes") }.isEmpty, "deleted items drop out")
    }

    @Test func schedulingATaskReplacesItsBlock() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let task = try store.addTask(title: "Renew passport", quadrant: .plan)
        let at = { (d: Int, h: Int) in cal.date(from: DateComponents(year: 2027, month: 1, day: d, hour: h))! }
        try store.schedule(task.id, at: at(5, 10), calendar: cal)
        try store.schedule(task.id, at: at(6, 14), calendar: cal)
        let next = try db.writer.read { try Queries.nextBlocks($0, from: "2027-01-01") }
        #expect(next[task.id]?.date == "2027-01-06" && next[task.id]?.startMin == 14 * 60, "a new time replaces the old block")
        #expect(try db.writer.read { try Queries.blocks($0, date: "2027-01-05") }.isEmpty)
        try store.schedule(task.id, at: nil, calendar: cal)
        #expect(try db.writer.read { try Queries.nextBlocks($0, from: "2027-01-01") }[task.id] == nil)
    }

    @Test func editFileAndDeleteASavedItem() throws {
        let db = try AppDatabase.inMemory()
        try SampleData.load(into: db)
        let store = Store(db)
        let link = try #require(try db.writer.read(Queries.inbox).saved.first { $0.kind == .link })

        try store.edit(link.id, title: "  Durable Objects rules ", body: "Reread")
        let edited = try #require(try store.item(link.id))
        #expect(edited.title == "Durable Objects rules" && edited.body == "Reread" && edited.updatedAt > link.updatedAt)
        try store.edit(link.id, title: " ", body: "ignored")
        #expect(try store.item(link.id)?.title == "Durable Objects rules", "a blank title is refused")

        try store.file(link.id)
        #expect(try store.item(link.id)?.inboxAt == nil)
        #expect(!(try db.writer.read(Queries.inbox).saved.contains { $0.id == link.id }))
        #expect(try db.writer.read(Queries.library).contains { $0.id == link.id }, "filed items stay in the Library")

        try store.delete(link.id)
        #expect(try store.item(link.id)?.deletedAt != nil, "deletes are soft so they sync")
        #expect(!(try db.writer.read(Queries.library).contains { $0.id == link.id }))
        #expect(try store.pendingCount() == 1, "every change is queued for the same row")
    }

    @Test func tickingADoTaskUpdatesCounts() throws {
        let db = try AppDatabase.inMemory()
        try SampleData.load(into: db)
        let store = Store(db)
        let task = try db.writer.read(Queries.inbox).todo.first { $0.quadrant == .do }!
        try store.toggleDone(task.id)
        var inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.doOpen == 2)
        let matrix = try db.writer.read(Queries.matrix)
        #expect(matrix[.do]?.filter { !$0.isDone }.count == 2)
        try store.toggleDone(task.id)
        inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.doOpen == 3)
    }

    @Test func matrixAndToday() throws {
        let db = try AppDatabase.inMemory()
        let now = Date()
        try SampleData.load(into: db, now: now)
        let matrix = try db.writer.read(Queries.matrix)
        #expect(Quadrant.allCases.map { matrix[$0]?.count ?? 0 } == [3, 5, 2, 4], "done tasks leave the quadrants")
        #expect(try db.writer.read(Queries.completed).count == 1)
        let today = dayString(now)
        let blocks = try db.writer.read { try Queries.blocks($0, date: today) }
        #expect(blocks.map(\.startMin) == [510, 585, 660, 780, 870, 960])
        #expect(try db.writer.read { try Queries.dayNote($0, date: today) } != nil)
    }

    @Test func doneTasksMoveToCompletedAndClear() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let inboxTask = try store.addTask(title: "Pay rent", quadrant: .do)
        var filed = try store.addTask(title: "Book flights", quadrant: .plan)
        try store.file(filed.id)
        filed = try #require(try store.item(filed.id))
        let open = try store.addTask(title: "Call mum", quadrant: .do)

        try store.toggleDone(inboxTask.id)
        try store.toggleDone(filed.id)
        var inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.todo.map(\.id) == [open.id] && inbox.completed.map(\.id) == [inboxTask.id])
        #expect(inbox.openCount == 1)
        #expect(try db.writer.read(Queries.matrix)[.do]?.map(\.id) == [open.id])
        #expect(Set(try db.writer.read(Queries.completed).map(\.id)) == [inboxTask.id, filed.id], "one Completed list across quadrants")

        try store.toggleDone(inboxTask.id)
        inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.completed.isEmpty && inbox.todo.contains { $0.id == inboxTask.id }, "un-ticking moves it back")
        try store.toggleDone(inboxTask.id)

        #expect(try store.clearCompleted(inboxOnly: true).count == 1)
        #expect(try store.item(inboxTask.id)?.deletedAt != nil && store.item(filed.id)?.deletedAt == nil, "Inbox Clear leaves filed tasks")
        #expect(try store.clearCompleted().count == 1)
        #expect(try store.item(filed.id)?.deletedAt != nil, "deletes are soft so they sync")
        #expect(try db.writer.read(Queries.completed).isEmpty && store.item(open.id)?.deletedAt == nil)
    }

    @Test func textAndNotesSwapKinds() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let text = try store.save(Item(kind: .text, title: "Quote", body: "Ship small", meta: ["source": .string("mcp")]))
        try store.move(text.id, to: .note)
        let note = try #require(try store.item(text.id))
        #expect(note.kind == .note && note.title == "Quote" && note.body == "Ship small" && note.meta["source"]?.stringValue == "mcp")
        #expect(try db.writer.read(Queries.notes).contains { $0.id == text.id })
        #expect(!(try db.writer.read(Queries.library).contains { $0.id == text.id }))
        try store.move(text.id, to: .text)
        #expect(try store.item(text.id)?.kind == .text)
        #expect(try db.writer.read(Queries.notes).contains { $0.id == text.id }, "text entries read as notes")
        #expect(!(try db.writer.read(Queries.library).contains { $0.id == text.id }), "the Library is links, images and videos")

        try store.setDayNote("2027-01-04", body: "Dentist")
        let day = try #require(try db.writer.read { try Queries.dayNote($0, date: "2027-01-04") })
        try store.move(day.id, to: .text)
        #expect(try store.item(day.id)?.kind == .note, "day notes stay notes")
        let task = try store.addTask(title: "t", quadrant: .do)
        try store.move(task.id, to: .note)
        #expect(try store.item(task.id)?.kind == .task)
    }

    @Test func captureKinds() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        #expect(try store.capture("https://example.com/x").kind == .link)
        #expect(try store.capture("an idea").kind == .note)
        let t = try store.capture("call mum", asTask: true)
        #expect(t.kind == .task && t.quadrant == .do && t.inboxAt != nil)
    }

    @MainActor @Test func captureToTodayBlocksTheNextFreeHalfHour() throws {
        let db = try AppDatabase.inMemory()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let now = cal.date(bySettingHour: 10, minute: 42, second: 0, of: Date())!
        try SampleData.load(into: db, now: now)
        let model = NookModel(db: db, settings: SyncSettings(secrets: MemoryStore(), defaults: UserDefaults(suiteName: "nook.tests.\(UUID().uuidString)")!),
                              networking: false, now: now)
        model.captureTask("Check SideStore pairing file", quadrant: .plan, today: true, now: now)
        let blocks = try db.writer.read { try Queries.blocks($0, date: dayString(now)) }
        let added = try #require(blocks.first { $0.title == "Check SideStore pairing file" })
        // 11:00 is taken by the data model doc until 12:30.
        #expect(added.startMin == 750 && added.endMin == 780)
        #expect(try Store(db).item(added.itemId!)?.quadrant == .plan)
    }

    @Test func itemRoundTripsThroughTheContractJSON() throws {
        let json = #"{"id":"a","kind":"task","title":"Q","body":"","meta":{"tags":["home"]},"quadrant":"plan","doneAt":null,"inboxAt":5,"createdAt":1,"updatedAt":2,"deletedAt":null}"#
        let item = try JSONDecoder().decode(Item.self, from: Data(json.utf8))
        #expect(item.tags == ["home"] && item.quadrant == .plan)
        let db = try AppDatabase.inMemory()
        try db.writer.write { try item.save($0) }
        let back = try db.writer.read { try Item.fetchOne($0, key: "a") }
        #expect(back == item)
    }
}
