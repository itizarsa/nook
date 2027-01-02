import Foundation
import Testing
@testable import NookKit

@Suite(.serialized)
struct ShareUploadTests {
    let server = StubServer()
    let captures = PendingCaptures(dir: FileManager.default.temporaryDirectory.appendingPathComponent("share-\(newID())"))
    let settings: SyncSettings

    init() {
        let defaults = UserDefaults(suiteName: "nook.test.shareupload")!
        defaults.set("https://nook.test", forKey: SyncSettings.urlKey)
        defaults.set("test-client.access", forKey: SyncSettings.clientIdKey)
        settings = SyncSettings(secrets: MemoryStore([SyncSettings.clientSecretAccount: "test-secret"]), defaults: defaults)
    }

    @Test func aShareReachesTheServerWithoutTheApp() async throws {
        try captures.add(PendingCapture(kind: .link, url: "https://example.com/a"))
        #expect(await ShareUpload.run(captures, settings: settings, session: server.session()))
        #expect(captures.all().isEmpty)
        #expect(server.items.values.map(\.kind) == [.link])
    }

    @Test func offlineLeavesTheShareForTheApp() async throws {
        server.offline = true
        try captures.add(PendingCapture(kind: .text, text: "Later"))
        #expect(await ShareUpload.run(captures, settings: settings, session: server.session()) == false)
        #expect(captures.all().count == 1)
    }

    @Test func anArchivedUIImageGivesUpItsImage() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let archive: [String: Any] = ["$archiver": "NSKeyedArchiver", "$objects": ["$null", Data([0xFF, 0xD8, 0xFF]), png]]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("archived-\(newID())")
        try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0).write(to: url)
        ArchivedImage.repair(url)
        #expect(try Data(contentsOf: url) == png)
    }
}
