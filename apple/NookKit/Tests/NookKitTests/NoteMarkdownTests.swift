import Testing
@testable import NookKit

struct NoteMarkdownTests {
    typealias B = NoteMarkdown.Block

    @Test func readsTheImportedBlocks() {
        let body = """
        ## Setup
        Intro line
        continues here

        ### Steps
        - one
          - nested
        1. first
        2) second
        - [ ] todo
          - [x] sub done
            - [ ] deeper

            brew install mise
            mise use node
        After
        """
        #expect(NoteMarkdown.blocks(body) == [
            .heading("Setup", level: 2),
            .paragraph("Intro line continues here"),
            .heading("Steps", level: 3),
            .bullet("one", depth: 0),
            .bullet("nested", depth: 1),
            .numbered("first", number: "1", depth: 0),
            .numbered("second", number: "2", depth: 0),
            .check("todo", checked: false, depth: 0, line: 9),
            .check("sub done", checked: true, depth: 1, line: 10),
            .check("deeper", checked: false, depth: 2, line: 11),
            .code("brew install mise\nmise use node"),
            .paragraph("After"),
        ])
    }

    @Test func fencedCodeKeepsItsLines() {
        #expect(NoteMarkdown.blocks("```\n- not a list\n  # nor a heading\n```") == [.code("- not a list\n  # nor a heading")])
    }

    @Test func aHashWithoutASpaceIsNotAHeading() {
        #expect(NoteMarkdown.blocks("#tag here") == [.paragraph("#tag here")])
    }

    @Test func toggleRewritesOnlyThatLinesBox() {
        let body = "- [ ] a\n  - [ ] b\n    - [x] c\n- [ ] b"
        #expect(NoteMarkdown.toggle(body, line: 1) == "- [ ] a\n  - [x] b\n    - [x] c\n- [ ] b")
        #expect(NoteMarkdown.toggle(body, line: 2) == "- [ ] a\n  - [ ] b\n    - [ ] c\n- [ ] b")
        #expect(NoteMarkdown.toggle("- [X] up", line: 0) == "- [ ] up")
        #expect(NoteMarkdown.toggle("- plain [ ] text", line: 0) == "- plain [ ] text")
        #expect(NoteMarkdown.toggle(body, line: 9) == body)
        // The box each parsed check reports is the one toggle flips.
        for case .check(_, let on, _, let line) in NoteMarkdown.blocks(body) {
            guard case .check(_, let after, _, _)? = NoteMarkdown.blocks(NoteMarkdown.toggle(body, line: line)).first(where: {
                if case .check(_, _, _, line) = $0 { true } else { false }
            }) else { Issue.record("check on line \(line) lost"); continue }
            #expect(after == !on)
        }
    }

    @Test func inlinesFindMentionsLinksAndBareURLs() {
        #expect(NoteMarkdown.inlines("See @[Plan](nook://item/abc), [docs](https://a.dev/x) and https://b.dev/y.") == [
            .text("See "),
            .mention(title: "Plan", id: "abc"),
            .text(", "),
            .link(text: "docs", url: "https://a.dev/x"),
            .text(" and "),
            .link(text: "https://b.dev/y", url: "https://b.dev/y"),
            .text("."),
        ])
        #expect(NoteMarkdown.inlines("(https://en.wikipedia.org/wiki/Foo_(bar))") == [
            .text("("), .link(text: "https://en.wikipedia.org/wiki/Foo_(bar)", url: "https://en.wikipedia.org/wiki/Foo_(bar)"), .text(")"),
        ])
        #expect(NoteMarkdown.inlines("[not a link](nowhere) plain") == [.text("[not a link](nowhere) plain")])
        #expect(NoteMarkdown.inlines("xhttps://no") == [.text("xhttps://no")])
    }
}
