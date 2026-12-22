import Foundation
import GRDB
import Testing
@testable import NookKit

@Suite(.serialized)
struct SyncEngineTests {
    let db: AppDatabase
    let store: Store
    let server = StubServer()
    let engine: SyncEngine

    init() throws {
        db = try AppDatabase.inMemory()
        store = Store(db)
        let client = APIClient(baseURL: URL(string: "https://nook.test")!, clientId: "test-client.access", clientSecret: "test-secret", session: server.session())
        engine = SyncEngine(db: db, client: client)
    }

    func local(_ id: String) throws -> Item? { try store.item(id) }

    @Test func pullStoresRowsAndAdvancesCursor() async throws {
        server.seed(Item(kind: .note, title: "From server", inboxAt: 1, createdAt: 1))
        #expect(await engine.sync() == .idle)
        #expect(try await engine.cursor() == "1")
        let inbox = try await db.writer.read(Queries.inbox)
        #expect(inbox.saved.map(\.title) == ["From server"])

        server.seed(Item(kind: .task, title: "Second", quadrant: .do, inboxAt: 2, createdAt: 2))
        #expect(await engine.sync() == .idle)
        let pull = server.requests.filter { $0.path == "/v1/changes" }
        #expect(pull.map(\.query) == [nil, "since=1"])
        #expect(try await engine.cursor() == "2")
        #expect(try await db.writer.read(Queries.inbox).todo.map(\.title) == ["Second"])
    }

    @Test func pushSendsQueuedRowsThenClearsQueue() async throws {
        let item = try store.capture("Buy milk", asTask: true)
        #expect(try store.pendingCount() == 1)
        #expect(await engine.sync() == .idle)
        #expect(try store.pendingCount() == 0)
        #expect(server.items[item.id]?.title == "Buy milk")
        #expect(server.requests.first?.method == "PUT")
        #expect(server.requests.first?.path == "/v1/items/\(item.id)")
    }

    @Test func conflictTakesTheServerRow() async throws {
        var item = try store.capture("Mine")
        // The server already holds a newer edit of the same row.
        var theirs = item
        theirs.title = "Theirs"
        theirs.updatedAt = item.updatedAt + 10_000
        server.seed(theirs)
        item.title = "Mine, edited"
        item.updatedAt -= 1
        try await db.writer.write { [item] in try item.save($0) }

        #expect(await engine.sync() == .idle)
        #expect(try local(item.id)?.title == "Theirs")
        #expect(try store.pendingCount() == 0)
    }

    @Test func offlineKeepsTheQueueForTheNextRound() async throws {
        server.offline = true
        let item = try store.capture("Offline capture")
        try store.toggleDone(try store.capture("Task", asTask: true).id)
        #expect(await engine.sync() == .offline)
        #expect(try store.pendingCount() == 2)
        #expect(try local(item.id)?.title == "Offline capture")

        server.offline = false
        #expect(await engine.sync() == .idle)
        #expect(try store.pendingCount() == 0)
        #expect(server.items.count == 2)
    }

    @Test func answerPostsToTheQuestionEndpoint() async throws {
        let q = Item(kind: .question, title: "Ship it?", meta: SampleData.question(agent: "claude", choices: ["Yes", "No"]), inboxAt: 1, createdAt: 1)
        server.seed(q)
        await engine.sync()
        try store.answer(q.id, choice: 1)
        #expect(try await db.writer.read(Queries.inbox).answered.count == 1)
        #expect(await engine.sync() == .idle)
        #expect(server.requests.contains { $0.method == "POST" && $0.path == "/v1/questions/\(q.id)/answer" })
        #expect(server.items[q.id]?.question?.answerText == "No")
        #expect(try store.pendingCount() == 0)
    }

    @Test func pullKeepsNewerLocalEdits() async throws {
        let item = try store.capture("Local newer")
        var older = item
        older.title = "Server older"
        older.updatedAt = item.updatedAt - 5
        server.seed(older)
        try await engine.pull()
        #expect(try local(item.id)?.title == "Local newer")
        #expect(try store.pendingCount() == 1)
    }

    @Test func pullReplacesLinksOfChangedItems() async throws {
        var note = Item(kind: .note, title: "Note", createdAt: 1)
        let a = Item(kind: .task, title: "A", quadrant: .do, createdAt: 1)
        let b = Item(kind: .task, title: "B", quadrant: .do, createdAt: 1)
        for item in [note, a, b] { server.seed(item) }
        server.links = [MentionLink(fromId: note.id, toId: a.id)]
        await engine.sync()
        #expect(try await db.writer.read { try Queries.backlinks($0, to: a.id) }.map(\.id) == [note.id])

        // The note now mentions B instead of A.
        note.updatedAt = 2
        server.seed(note)
        server.links = [MentionLink(fromId: note.id, toId: b.id)]
        await engine.sync()
        #expect(try await db.writer.read { try Queries.backlinks($0, to: a.id) }.isEmpty)
        #expect(try await db.writer.read { try Queries.backlinks($0, to: b.id) }.map(\.id) == [note.id])
    }

    @Test func wrongTokenFails() async throws {
        let client = APIClient(baseURL: URL(string: "https://nook.test")!, clientId: "test-client.access", clientSecret: "nope", session: server.session())
        let other = SyncEngine(db: db, client: client)
        if case .failed = await other.sync() {} else { Issue.record("expected failure") }
    }
}
