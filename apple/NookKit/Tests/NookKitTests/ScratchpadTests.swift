import Foundation
import GRDB
import Testing
@testable import NookKit

struct ScratchpadTests {
    @Test func createdOnFirstWriteThenEditedInPlace() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        #expect(try store.setScratchpad("") == nil, "an empty first write makes no note")
        let pad = try #require(try store.setScratchpad("hello"))
        #expect(pad.kind == .note && pad.inboxAt == nil && pad.meta["scratchpad"] == .bool(true))
        try store.setScratchpad("hello\nworld")
        let again = try #require(try db.writer.read(Queries.scratchpad))
        #expect(again.id == pad.id && again.body == "hello\nworld")
        #expect(try db.writer.read(Queries.notes).isEmpty, "the pad stays out of Notes")
        #expect(try db.writer.read(Queries.inbox).saved.isEmpty, "and out of the Inbox")
        #expect(try db.writer.read { try Queries.search($0, "world") }.isEmpty, "and out of search")
    }

    @Test func oldestLiveScratchpadWins() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        let meta: JSONObject = ["scratchpad": .bool(true)]
        try store.save(Item(id: "b", kind: .note, title: "Scratchpad", body: "newer", meta: meta, createdAt: 200))
        try store.save(Item(id: "a", kind: .note, title: "Scratchpad", body: "older", meta: meta, createdAt: 100))
        #expect(try db.writer.read(Queries.scratchpad)?.id == "a")
        try store.delete("a")
        #expect(try db.writer.read(Queries.scratchpad)?.id == "b")
    }

    @Test func moveToNotesFilesTheTextAndClearsThePad() throws {
        let db = try AppDatabase.inMemory()
        let store = Store(db)
        #expect(try store.moveScratchpadToNotes() == nil)
        try store.setScratchpad("Groceries #home\n- milk\n- eggs")
        let note = try #require(try store.moveScratchpadToNotes())
        #expect(note.title == "Groceries" && note.body == "- milk\n- eggs" && note.tags == ["home"])
        #expect(try db.writer.read(Queries.scratchpad)?.body == "")
        #expect(try db.writer.read(Queries.notes).map(\.id) == [note.id])
    }
}

struct LiveMarkdownTests {
    typealias S = LiveMarkdown.Span
    let away = NSRange(location: NSNotFound, length: 0)

    func styled(_ text: String, _ style: LiveMarkdown.Style, selection: NSRange? = nil) -> [String] {
        LiveMarkdown.spans(text, selection: selection ?? away).filter { $0.style == style }.map { (text as NSString).substring(with: $0.range) }
    }

    @Test func headingHidesItsHashesOffTheActiveLine() {
        let text = "# Title\nbody"
        #expect(styled(text, .heading(1)) == ["Title"])
        #expect(styled(text, .hidden) == ["# "])
        // Caret on the heading line: the hashes show, dimmed.
        #expect(styled(text, .syntax, selection: NSRange(location: 3, length: 0)) == ["# "])
        #expect(styled(text, .hidden, selection: NSRange(location: 3, length: 0)).isEmpty)
        // Caret at the start of the next line leaves the heading alone.
        #expect(styled(text, .hidden, selection: NSRange(location: 8, length: 0)) == ["# "])
        #expect(styled("### Deep", .heading(3)) == ["Deep"])
        #expect(styled("#nohash", .heading(1)).isEmpty, "a tag is not a heading")
    }

    @Test func emphasisCodeAndStrike() {
        let text = "a **bold** and *it* or _it2_ with `co**de**` ~~gone~~"
        #expect(styled(text, .bold) == ["bold"])
        #expect(styled(text, .italic) == ["it", "it2"])
        #expect(styled(text, .code) == ["co**de**"], "emphasis inside code stays literal")
        #expect(styled(text, .strike) == ["gone"])
        #expect(styled(text, .hidden) == ["`", "`", "**", "**", "~~", "~~", "*", "*", "_", "_"])
        #expect(styled("2 * 3 * 4", .italic).isEmpty)
        #expect(styled("snake_case_name", .italic).isEmpty)
    }

    @Test func linksMentionsAndBareURLs() {
        let text = "see [docs](https://x.dev/a) and @[Plan](nook://item/abc) or https://y.dev/b."
        let links = LiveMarkdown.spans(text, selection: away).compactMap { s -> String? in
            if case .link(let url) = s.style { "\((text as NSString).substring(with: s.range))=\(url)" } else { nil }
        }
        #expect(links == ["docs=https://x.dev/a", "Plan=nook://item/abc", "https://y.dev/b.=https://y.dev/b."])
        #expect(styled(text, .hidden) == ["[", "](https://x.dev/a)", "@[", "](nook://item/abc)"])
    }

    @Test func listsAndChecklists() {
        let text = "- one\n  * two\n3. three\n- [ ] open\n- [x] shut"
        #expect(styled(text, .marker) == ["-", "*", "3.", "[ ]", "[x]"])
        #expect(styled(text, .done) == ["shut"])
        #expect(styled(text, .hidden).isEmpty, "list markers never hide")
    }

    @Test func fencedAndIndentedCode() {
        let text = "```\nlet **a** = 1\n```\n    indented\n> quoted"
        #expect(styled(text, .codeBlock) == ["let **a** = 1", "    indented"])
        #expect(styled(text, .bold).isEmpty)
        #expect(styled(text, .hidden) == ["```", "```", "> "])
        #expect(styled(text, .quote) == ["quoted"])
    }

    @Test func rangesUseUTF16() {
        let text = "😀 **hi**"
        #expect(styled(text, .bold) == ["hi"])
    }

    @Test func toggleBoxTicksOnlyThatLine() {
        let text = "- [ ] a\n- [x] b"
        #expect(LiveMarkdown.toggleBox(text, at: 3) == "- [x] a\n- [x] b")
        #expect(LiveMarkdown.toggleBox(text, at: 11) == "- [ ] a\n- [ ] b")
        #expect(LiveMarkdown.toggleBox(text, at: 6) == nil, "a click on the text is not a click on the box")
        #expect(LiveMarkdown.toggleBox("plain", at: 1) == nil)
    }
}
