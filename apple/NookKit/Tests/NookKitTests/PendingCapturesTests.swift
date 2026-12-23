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

    @Test func appGroupPrefersTheAltStoreGroup() {
        #expect(AppGroup.identifier(info: [:]) == "group.dev.itizarsa.nook")
        #expect(AppGroup.identifier(info: ["ALTAppGroups": ["group.com.rileytestut.AltStore.ABCDE12345", "group.dev.itizarsa.nook.ABCDE12345"]])
                == "group.dev.itizarsa.nook.ABCDE12345")
        #expect(AppGroup.identifier(info: ["ALTAppGroups": ["group.other.ABCDE12345"]]) == "group.other.ABCDE12345")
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
}
