import Foundation
import Testing
@testable import NookKit

/// Checklists in a task's note, and the free slots its Schedule menu offers.
@Suite struct TaskDetailTests {
    @Test func countsTickedBoxes() {
        #expect(NoteMarkdown.progress("Two quotes\n- [x] a\n- [ ] b\n  - [X] c").map { [$0.done, $0.total] } == [2, 3])
        #expect(NoteMarkdown.progress("No boxes\n- bullet") == nil)
    }

    @Test func checklistStartsOnItsOwnLine() {
        #expect(NoteMarkdown.addingCheck("") == "- [ ] ")
        #expect(NoteMarkdown.addingCheck("Two quotes\n") == "Two quotes\n\n- [ ] ")
    }

    @Test(arguments: [
        ("- [x] a", 7, "- [x] a\n- [ ] ", 14),
        ("- a\n- b", 3, "- a\n- \n- b", 6),
        ("  2. two", 8, "  2. two\n  3. ", 14),
        ("- ab", 3, "- a\n- b", 6),
    ])
    func returnContinuesAList(_ body: String, _ caret: Int, _ out: String, _ at: Int) throws {
        let r = try #require(NoteMarkdown.continueList(body, at: caret))
        #expect(r.body == out)
        #expect(r.caret == at)
    }

    @Test func returnOnAnEmptyItemEndsTheList() throws {
        let r = try #require(NoteMarkdown.continueList("- [ ] a\n- [ ] ", at: 14))
        #expect(r.body == "- [ ] a\n")
        #expect(r.caret == 8)
    }

    @Test func returnOutsideAListIsPlain() {
        #expect(NoteMarkdown.continueList("plain", at: 5) == nil)
        #expect(NoteMarkdown.continueList("- a\n", at: 4) == nil)
        #expect(NoteMarkdown.continueList("- a", at: 0) == nil)
    }

    @Test func findsATypedNewline() {
        #expect(NoteMarkdown.typedNewline(from: "- a", to: "- a\n") == 3)
        #expect(NoteMarkdown.typedNewline(from: "ab", to: "a\nb") == 1)
        #expect(NoteMarkdown.typedNewline(from: "ab", to: "abc") == nil)
        #expect(NoteMarkdown.typedNewline(from: "ab", to: "a\nbcd") == nil)
    }

    @Test func freeStartSkipsTakenTimes() {
        let taken = [Block(date: "2027-01-04", startMin: 540, endMin: 600, title: "a"), Block(date: "2027-01-04", startMin: 630, endMin: 645, title: "b")]
        #expect(Block.freeStart(in: taken, from: 540) == 600)
        #expect(Block.freeStart(in: taken, from: 541, minutes: 60) == 660)
        #expect(Block.freeStart(in: [], from: 541) == 570)
        #expect(Block.freeStart(in: [], from: 23 * 60 + 45) == nil)
    }
}
