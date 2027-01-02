import Foundation
import GRDB
import Testing
@testable import NookKit

@Suite(.serialized)
struct PendingCapturesTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("nook-captures-\(newID())", isDirectory: true)
    let db: AppDatabase
    let store: Store
    let captures: PendingCaptures
    let media: LocalMedia
    let server = StubServer()

    init() throws {
        db = try AppDatabase.inMemory()
        store = Store(db)
        captures = PendingCaptures(dir: root.appendingPathComponent("Captures"))
        media = LocalMedia(dir: root.appendingPathComponent("Media"))
    }

    /// A 1×1 PNG, handed to `add` as the extension would after loading an attachment.
    func png() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(newID()).png")
        try Self.pngBytes.write(to: url)
        return url
    }

    static let pngBytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!

    func engine() -> SyncEngine {
        let client = APIClient(baseURL: URL(string: "https://nook.test")!, clientId: "test-client.access", clientSecret: "test-secret", session: server.session())
        return SyncEngine(db: db, client: client, captures: captures, media: media)
    }

    @Test func writeReadIngestDelete() throws {
        let link = PendingCapture(kind: .link, title: "Swift Testing", url: "https://developer.apple.com/xcode/swift-testing/", note: "Read later", createdAt: 1)
        let text = PendingCapture(kind: .text, text: "First line\nSecond line", note: "From a book", createdAt: 2)
        let image = PendingCapture(kind: .image, title: "Photo", mime: "image/png", createdAt: 3)
        try captures.add(link)
        try captures.add(text)
        let src = try png()
        try captures.add(image, media: src)
        #expect(!FileManager.default.fileExists(atPath: src.path), "the media file is moved in")
        // A half-written capture from a killed extension is not listed.
        try FileManager.default.createDirectory(at: captures.dir.appendingPathComponent(".tmp-\(newID())"), withIntermediateDirectories: true)

        let pending = captures.all()
        #expect(pending.map(\.id) == [link.id, text.id, image.id])
        #expect(try Data(contentsOf: try #require(captures.mediaURL(pending[2]))) == Self.pngBytes)

        let stored = captures.ingest(into: store, media: media)
        #expect(stored.map(\.id) == [link.id, text.id, image.id])
        #expect(captures.all().isEmpty)
        #expect(try store.pendingCount() == 3, "every capture is queued for sync")

        let l = try #require(try store.item(link.id))
        #expect(l.kind == .link && l.title == "Swift Testing" && l.body == "Read later" && l.inboxAt != nil)
        #expect(l.url == "https://developer.apple.com/xcode/swift-testing/" && l.meta["siteName"]?.stringValue == "developer.apple.com")
        let t = try #require(try store.item(text.id))
        #expect(t.kind == .text && t.title == "First line" && t.body == "First line\nSecond line\n\nFrom a book")
        let i = try #require(try store.item(image.id))
        #expect(i.kind == .image && i.title == "Photo")
        #expect(i.meta["mime"] == .string("image/png") && i.meta["bytes"] == .number(Double(Self.pngBytes.count)))
        #expect(i.meta["width"] == .number(1) && i.meta["height"] == .number(1) && i.meta["mediaKey"] == nil)
        #expect(try Data(contentsOf: try #require(media.file(for: image.id))) == Self.pngBytes)

        let inbox = try db.writer.read(Queries.inbox)
        #expect(Set(inbox.saved.map(\.id)) == [link.id, text.id, image.id])
    }

    @Test func ingestingTheSameCaptureTwiceStoresOneItem() throws {
        let capture = PendingCapture(kind: .image, title: "Twice", mime: "image/png")
        try captures.add(capture, media: try png())
        let first = captures.ingest(into: store, media: media)
        let item = try #require(try store.item(capture.id))

        // The app died after storing the item but before deleting the capture.
        try captures.add(capture, media: try png())
        #expect(captures.ingest(into: store, media: media).isEmpty)
        #expect(first.count == 1 && captures.all().isEmpty)
        #expect(try db.writer.read { try Item.fetchCount($0) } == 1)
        #expect(try store.item(capture.id) == item, "the stored item is left alone")
    }

    @Test func syncTakesCapturesInAndUploadsMediaOnce() async throws {
        let capture = PendingCapture(kind: .image, title: "Upload me", mime: "image/png")
        try captures.add(capture, media: try png())
        let engine = engine()

        #expect(await engine.sync() == .idle)
        #expect(captures.all().isEmpty)
        let uploads = server.requests.filter { $0.path == "/v1/media" }
        #expect(uploads.count == 1 && uploads[0].method == "POST" && uploads[0].mime == "image/png" && uploads[0].body == Self.pngBytes)
        let key = try #require(server.items[capture.id]?.meta["mediaKey"]?.stringValue)
        #expect(server.media[key]?.data == Self.pngBytes)
        #expect(try store.item(capture.id)?.meta["mediaKey"]?.stringValue == key)
        #expect(try store.pendingCount() == 0)

        try store.toggleDone(capture.id) // any later edit
        #expect(await engine.sync() == .idle)
        #expect(server.requests.filter { $0.path == "/v1/media" }.count == 1)
    }

    @Test func offlineUploadKeepsTheItemQueued() async throws {
        let capture = PendingCapture(kind: .video, title: "Clip", mime: "video/mp4")
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("\(newID()).mp4")
        try Data(repeating: 7, count: 4096).write(to: clip)
        try captures.add(capture, media: clip)
        server.offline = true
        let engine = engine()
        #expect(await engine.sync() == .offline)
        #expect(try store.pendingCount() == 1 && captures.all().isEmpty)
        #expect(try store.item(capture.id)?.meta["mediaKey"] == nil)

        server.offline = false
        #expect(await engine.sync() == .idle)
        #expect(server.items[capture.id]?.meta["mediaKey"] != nil)
        #expect(server.items[capture.id]?.meta["bytes"] == .number(4096))
    }

    // MARK: Destinations

    /// 10:10 on a fixed day in UTC, so the Today block lands at 10:30.
    static let calendar: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static let morning = Date(timeIntervalSince1970: 1_797_984_000 + 36_600) // 2026-12-23 10:10 UTC

    func ingest() -> [Item] { captures.ingest(into: store, media: media, now: Self.morning, calendar: Self.calendar) }

    @Test(arguments: [(CaptureDestination.do, Quadrant.do), (.plan, .plan), (.today, .do)])
    func aLinkSentToATaskPillBecomesThatTask(destination: CaptureDestination, quadrant: Quadrant) throws {
        let target = PendingCapture.TaskTarget(title: "Read the Swift Testing guide", destination: destination)
        let link = PendingCapture(kind: .link, title: "Swift Testing", url: "https://developer.apple.com/xcode/swift-testing/", note: "Before Friday", task: target)
        try captures.add(link)
        let stored = ingest()
        #expect(Set(stored.map(\.id)) == [target.id, link.id] && captures.all().isEmpty)

        let task = try #require(try store.item(target.id))
        #expect(task.kind == .task && task.quadrant == quadrant && task.title == "Read the Swift Testing guide" && task.inboxAt != nil)
        #expect(task.body == "Before Friday\n\n@[Swift Testing](nook://item/\(link.id))")
        let l = try #require(try store.item(link.id))
        #expect(l.kind == .link && l.url == "https://developer.apple.com/xcode/swift-testing/" && l.title == "Swift Testing")
        #expect(l.inboxAt == nil && l.body.isEmpty, "the link waits in the Library; the note is on the task")
        #expect(try db.writer.read { try Queries.backlinks($0, to: link.id) }.map(\.id) == [task.id])

        let inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.todo.map(\.id).contains(task.id) && inbox.saved.isEmpty)
        #expect(try db.writer.read(Queries.matrix)[quadrant]?.map(\.id).contains(task.id) == true)
        #expect(try db.writer.read(Queries.library).map(\.id) == [link.id])

        let blocks = try db.writer.read { try Queries.blocks($0, date: dayString(Self.morning, calendar: Self.calendar)) }
        if destination == .today {
            #expect(blocks.count == 1 && blocks[0].itemId == task.id && blocks[0].startMin == 630 && blocks[0].endMin == 660)
        } else {
            #expect(blocks.isEmpty)
        }
    }

    @Test func mediaSentToDoIsAttachedAndUploadable() throws {
        let target = PendingCapture.TaskTarget(title: "Frame the whiteboard", destination: .do)
        let first = PendingCapture(kind: .image, title: "Board", mime: "image/png", createdAt: 1, task: target)
        let second = PendingCapture(kind: .image, title: "Board [2]", mime: "image/png", createdAt: 2, task: target)
        try captures.add(first, media: try png())
        try captures.add(second, media: try png())
        ingest()

        let task = try #require(try store.item(target.id))
        #expect(task.quadrant == .do)
        #expect(task.body == "@[Board](nook://item/\(first.id))\n@[Board (2)](nook://item/\(second.id))", "one task mentions every attachment")
        for c in [first, second] {
            let i = try #require(try store.item(c.id))
            #expect(i.kind == .image && i.inboxAt == nil && i.meta["width"] == .number(1))
            #expect(try Data(contentsOf: try #require(media.file(for: c.id))) == Self.pngBytes, "the local copy waits for upload")
        }
        #expect(try db.writer.read { try Item.fetchCount($0) } == 3)
    }

    @Test func aShareTakenInAfterACrashKeepsOneTaskAndOneMention() throws {
        let target = PendingCapture.TaskTarget(title: "Watch", destination: .plan)
        let capture = PendingCapture(kind: .link, url: "https://example.com/talk", task: target)
        // The app stored the task, then died before storing the link.
        let item = PendingCaptures.item(for: capture, mediaURL: nil)
        _ = try PendingCaptures.attach(item, note: nil, to: target, store: store, now: Self.morning, calendar: Self.calendar)
        try captures.add(capture)
        ingest()

        let task = try #require(try store.item(target.id))
        #expect(task.body == "@[https://example.com/talk](nook://item/\(capture.id))")
        #expect(try store.item(capture.id) != nil)
        #expect(try db.writer.read { try Item.fetchCount($0) } == 2)
    }

    @Test func aShareSentToNoteIsFiledInNotesWithItsTextAndAttachments() throws {
        let target = PendingCapture.TaskTarget(title: "Charts idea", destination: .note)
        let text = PendingCapture(kind: .text, text: "Use a bar chart\nfor the weekly load", note: "From the WWDC talk", createdAt: 1, task: target)
        let link = PendingCapture(kind: .link, title: "Swift Charts", url: "https://developer.apple.com/documentation/charts", note: "From the WWDC talk", createdAt: 2, task: target)
        let image = PendingCapture(kind: .image, title: "Sketch", note: "From the WWDC talk", mime: "image/png", createdAt: 3, task: target)
        try captures.add(text)
        try captures.add(link)
        try captures.add(image, media: try png())
        ingest()
        #expect(captures.all().isEmpty)

        let note = try #require(try store.item(target.id))
        #expect(note.kind == .note && note.title == "Charts idea" && note.inboxAt == nil && note.quadrant == nil)
        #expect(note.body.hasPrefix("From the WWDC talk\n\nUse a bar chart\nfor the weekly load"))
        #expect(note.body.contains("@[Swift Charts](nook://item/\(link.id))\n@[Sketch](nook://item/\(image.id))"), "mentions stack one per line")
        #expect(try store.item(text.id) == nil, "shared text is the note's body, not its own item")

        #expect(try db.writer.read(Queries.notes).map(\.id) == [target.id])
        let inbox = try db.writer.read(Queries.inbox)
        #expect(inbox.todo.isEmpty && inbox.saved.isEmpty, "nothing is left in the Inbox")
        #expect(Set(try db.writer.read(Queries.library).map(\.id)) == [link.id, image.id])
        #expect(try db.writer.read { try Queries.backlinks($0, to: image.id) }.map(\.id) == [target.id])
        #expect(try db.writer.read { try Queries.blocks($0, date: dayString(Self.morning, calendar: Self.calendar)) }.isEmpty)
    }

    @Test func sharedTextSentToNoteIsAddedOnceAfterACrash() throws {
        let target = PendingCapture.TaskTarget(title: "", destination: .note)
        let text = PendingCapture(kind: .text, text: "A line worth keeping", task: target)
        try captures.add(text)
        ingest()
        // The app stored the note, then died before deleting the capture.
        try captures.add(text)
        ingest()
        let note = try #require(try store.item(target.id))
        #expect(note.title == "A line worth keeping" && note.body == "A line worth keeping")
        #expect(try db.writer.read { try Item.fetchCount($0) } == 1)
    }

    @Test func theNotePillMakesNoTask() {
        #expect(CaptureDestination.note.taskQuadrant == nil && CaptureDestination.note.quadrant == nil)
        #expect(CaptureDestination.note.toast == "Added to Notes" && CaptureDestination.note.label == "Note")
        #expect(CaptureDestination.allCases.last == .note)
    }

    @Test func typedTextCapturedAsANoteSkipsTheInbox() throws {
        let note = try store.captureNote("  Groceries\n- oat milk\n- bread \n")
        #expect(note.kind == .note && note.title == "Groceries" && note.body == "- oat milk\n- bread" && note.inboxAt == nil)
        #expect(try db.writer.read(Queries.notes).map(\.id) == [note.id])
        #expect(try db.writer.read(Queries.inbox).saved.isEmpty)
    }

    /// A capture.json as v0.2.1's Share Extension wrote it: no `task` key.
    @Test func v021FilesAreStillTakenIn() throws {
        let id = newID()
        let folder = captures.dir.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let json = #"{"id":"\#(id)","kind":"link","title":"Old share","url":"https://example.com","note":"From v0.2.1","createdAt":5}"#
        try Data(json.utf8).write(to: folder.appendingPathComponent("capture.json"))

        let pending = captures.all()
        #expect(pending.count == 1 && pending[0].task == nil)
        ingest()
        let item = try #require(try store.item(id))
        #expect(item.kind == .link && item.title == "Old share" && item.body == "From v0.2.1" && item.inboxAt != nil)
        #expect(try db.writer.read(Queries.inbox).saved.map(\.id) == [id])
    }

    /// The Mac's drops and pastes: the model keeps each capture and takes it in at once, media and task target included.
    @MainActor @Test func modelAddsCapturesAndTakesThemIn() throws {
        let model = NookModel(db: db, settings: SyncSettings(secrets: MemoryStore(), defaults: UserDefaults(suiteName: "nook.tests.\(newID())")!),
                              networking: false, captures: captures, media: media)
        #expect(model.acceptsMedia)
        let image = PendingCapture(kind: .image, title: "Dropped", mime: "image/png")
        let target = PendingCapture.TaskTarget(title: "", destination: .do)
        let link = PendingCapture(kind: .link, url: "https://example.com/a", task: target)
        let stored = model.addCaptures([(image, try png()), (link, nil)])
        #expect(stored.count == 3)
        #expect(media.file(for: image.id) != nil && captures.all().isEmpty)
        let task = try #require(try store.item(target.id))
        #expect(task.kind == .task && task.quadrant == .do && task.title == "https://example.com/a" && task.body.contains("nook://item/\(link.id)"))
        #expect(try store.item(image.id)?.inboxAt != nil)
    }

    @Test func tagsGoOnTheItemOrItsTask() throws {
        try captures.add(PendingCapture(kind: .link, title: "A", url: "https://example.com/a", tags: ["reading", "#Reading", "home"]))
        let task = PendingCapture.TaskTarget(title: "Read it #later", destination: .do)
        try captures.add(PendingCapture(id: "b", kind: .link, title: "B", url: "https://example.com/b", task: task, tags: ["reading"]))
        let note = PendingCapture.TaskTarget(title: "Quotes", destination: .note)
        try captures.add(PendingCapture(kind: .text, text: "Words", task: note, tags: ["books"]))
        let stored = captures.ingest(into: store, media: media)
        #expect(stored.first { $0.title == "A" }?.tags == ["reading", "home"])
        #expect(try store.item(task.id)?.tags == ["later", "reading"])
        #expect(try store.item("b")?.tags == [], "the attachment doesn't repeat its task's tags")
        #expect(try store.item(note.id)?.tags == ["books"])
    }

    @Test func capturesWrittenBeforeTagsStillDecode() throws {
        let old = #"{"id":"x","kind":"link","url":"https://example.com","createdAt":1}"#
        #expect(try JSONDecoder().decode(PendingCapture.self, from: Data(old.utf8)).tags == nil)
    }

    @Test func tagFileOffersRecentTagsFirst() throws {
        let file = TagFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("tags-\(newID()).json"))
        #expect(file.read() == [])
        for (title, tag, at) in [("a", "bread", 1), ("b", "testing", 3), ("c", "bread", 2)] as [(String, String, Millis)] {
            var item = Item(kind: .note, title: title, createdAt: at, updatedAt: at)
            item.tags = [tag]
            try db.writer.write { try item.save($0) }
        }
        file.write(try db.writer.read { try Queries.tagEntries($0) })
        let tags = file.read()
        #expect(tags == [.init(name: "testing", count: 1, lastUsed: 3), .init(name: "bread", count: 2, lastUsed: 2)])
        #expect(TagFile.choices(tags, typed: "", picked: ["Testing"]) == ["bread"])
        #expect(TagFile.choices(tags, typed: "#tes", picked: []) == ["testing"])
    }
}
