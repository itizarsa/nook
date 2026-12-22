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
        #expect(Quadrant.allCases.map { matrix[$0]?.count ?? 0 } == [4, 5, 2, 4])
        #expect(Quadrant.allCases.map { q in matrix[q]?.filter { !$0.isDone }.count ?? 0 } == [3, 5, 2, 4])
        let today = dayString(now)
        let blocks = try db.writer.read { try Queries.blocks($0, date: today) }
        #expect(blocks.map(\.startMin) == [510, 585, 660, 780, 870, 960])
        #expect(try db.writer.read { try Queries.dayNote($0, date: today) } != nil)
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
        let model = NookModel(db: db, networking: false, now: now)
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
