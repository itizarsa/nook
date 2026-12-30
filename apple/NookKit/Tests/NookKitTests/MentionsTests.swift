import Foundation
import GRDB
import Testing
@testable import NookKit

struct MentionsTests {
    @Test func findsTheQueryBeforeTheCursor() {
        #expect(Mentions.query(in: "See @dur")?.text == "dur")
        #expect(Mentions.query(in: "@Rules of")?.text == "Rules of", "titles with spaces still match")
        #expect(Mentions.query(in: "See @dur")?.offset == 4)
        #expect(Mentions.query(in: "(@x")?.text == "x")
        #expect(Mentions.query(in: "See @") == nil, "needs a letter after @")
        #expect(Mentions.query(in: "@ dur") == nil)
        #expect(Mentions.query(in: "me@mail.com") == nil, "an email is not a mention")
        #expect(Mentions.query(in: "@dur\nnext") == nil, "a line break ends it")
        #expect(Mentions.query(in: "@[Done](nook://item/1) more") == nil, "a token is not a query")
        let text = "a @dur b"
        #expect(Mentions.query(in: text, cursor: text.index(text.startIndex, offsetBy: 6))?.text == "dur")
    }

    @Test func insertReplacesTheQueryWithAToken() {
        var text = "See @dur"
        let q = Mentions.query(in: text)!
        let cursor = Mentions.insert(title: "Rules [v2]", id: "abc", replacing: q, in: &text)
        #expect(text == "See @[Rules (v2)](nook://item/abc) ")
        #expect(cursor == text.endIndex)

        var mid = "a @du tail"
        let m = Mentions.query(in: mid, cursor: mid.index(mid.startIndex, offsetBy: 5))!
        let c = Mentions.insert(title: "D", id: "1", replacing: m, in: &mid)
        #expect(mid == "a @[D](nook://item/1) tail")
        #expect(mid[c...] == "tail")
    }

    @Test func idsReadEveryToken() {
        let body = "@[A](nook://item/1) and @[B](nook://item/2), again @[A](nook://item/1) [x](https://x.com)"
        #expect(Mentions.ids(in: body) == ["1", "2"])
    }

    @MainActor @Test func savingABodyIndexesItsBacklinks() throws {
        let db = try AppDatabase.inMemory()
        let model = NookModel(db: db, settings: SyncSettings(secrets: MemoryStore(), defaults: UserDefaults(suiteName: "nook.test.mentions")!), networking: false)
        let target = try model.store.addTask(title: "Ship it", quadrant: .do)
        let note = try model.store.capture("Plan")
        var body = "Before @shi"
        Mentions.insert(title: target.title, id: target.id, replacing: Mentions.query(in: body)!, in: &body)
        model.updateBody(note.id, body)
        #expect(model.backlinks(target.id).map(\.id) == [note.id])
        model.updateBody(note.id, "No mention now")
        #expect(model.backlinks(target.id).isEmpty, "removing the token removes the backlink")
    }
}
