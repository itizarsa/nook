import AppKit
import XCTest

/// End-to-end checks of the Mac app on the seeded sample data (`-uitest`: fresh in-memory database).
/// XCUITest rather than e2e's desktop engine: that engine needs Accessibility and Screen Recording
/// grants that hosted GitHub macOS runners don't give.
@MainActor
final class NookMacUITests: XCTestCase {
    var app: XCUIApplication!

    // Async so it runs on the main actor with the rest of the class; sync setUp() is nonisolated.
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        launch()
    }

    /// `extra` must be pairs too: a stray argument is taken as a file to open, and then no window opens.
    func launch(_ extra: [String] = []) {
        if app.state != .notRunning { app.terminate() }
        app.launchArguments = ["-uitest", "YES", "-ApplePersistenceIgnoreState", "YES"] + extra
        app.launch()
        let inbox = app.descendants(matching: .any)["inbox"]
        if !inbox.waitForExistence(timeout: 20) {
            XCTFail("Inbox never appeared. state=\(app.state.rawValue) windows=\(app.windows.count)\n\(app.debugDescription)")
        }
    }

    /// Fails with the window's element tree, so CI logs show what was there instead.
    func require(_ el: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !el.waitForExistence(timeout: 5) {
            XCTFail("missing \(el)\n\(app.windows.firstMatch.debugDescription)", file: file, line: line)
        }
    }

    func label(_ id: String) -> String {
        let el = app.descendants(matching: .any)[id]
        XCTAssertTrue(el.waitForExistence(timeout: 5), "missing \(id)")
        return (el.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? el.label
    }

    func waitFor(_ id: String, toBe expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if label(id) == expected { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertEqual(label(id), expected, file: file, line: line)
    }

    func testInboxShowsSeededGroups() {
        for (id, count) in [("todo", "5"), ("saved", "4")] {
            XCTAssertTrue(app.staticTexts["section.\(id)"].waitForExistence(timeout: 5), id)
            waitFor("count.\(id)", toBe: count)
        }
        waitFor("nav.matrix", toBe: "14")
        XCTAssertTrue(app.descendants(matching: .any)["today-panel"].exists)
    }

    func testTickingDoTaskUpdatesCounts() {
        app.buttons["check.Pay electricity bill"].firstMatch.click()
        waitFor("nav.matrix", toBe: "13")
        waitFor("nav.inbox", toBe: "8")
    }

    func testCommandKCapturesToInbox() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        field.typeText("Buy oat milk\r")
        waitFor("count.saved", toBe: "5")
        XCTAssertTrue(app.descendants(matching: .any)["saved.Buy oat milk"].waitForExistence(timeout: 5))
    }

    func testCommandReturnAddsTaskInDo() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        field.typeText("Call the plumber")
        field.typeKey(.return, modifierFlags: .command)
        waitFor("nav.matrix", toBe: "15")
        XCTAssertTrue(app.descendants(matching: .any)["task.Call the plumber"].waitForExistence(timeout: 5))
    }

    func testCommandKAddsTaskToPlan() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        field.typeText("Book flights")
        // Inbox, Do, Plan.
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeText("\r")
        waitFor("nav.matrix", toBe: "15")
        app.buttons["nav.matrix"].firstMatch.click()
        waitFor("matrix.count.plan", toBe: "6")
    }

    func testMatrixTaskOpensAndRenames() {
        app.buttons["nav.matrix"].firstMatch.click()
        let row = app.descendants(matching: .any)["matrix.task.Pay electricity bill"].firstMatch
        require(row)
        row.click()
        require(app.descendants(matching: .any)["detail-panel"])
        let title = app.textFields["detail.title"].firstMatch
        require(title)
        title.click()
        title.typeKey("a", modifierFlags: .command)
        title.typeText("Pay power bill\r")
        require(app.descendants(matching: .any)["matrix.task.Pay power bill"])
    }

    func testMatrixTaskGetsADate() {
        app.buttons["nav.matrix"].firstMatch.click()
        let row = app.descendants(matching: .any)["matrix.task.Ask landlord about water meter"].firstMatch
        require(row)
        row.click()
        let schedule = app.buttons["detail.schedule"].firstMatch
        require(schedule)
        schedule.click()
        require(app.descendants(matching: .any)["detail.schedule.date"])
    }

    func testMatrixAddsTaskInQuadrant() {
        app.buttons["nav.matrix"].firstMatch.click()
        let field = app.textFields["matrix.add.delegate"].firstMatch
        require(field)
        field.click()
        field.typeText("Ask Sam for the keys\r")
        waitFor("matrix.count.delegate", toBe: "3")
    }

    func openSettings() {
        app.typeKey(",", modifierFlags: .command)
    }

    func testSignedOutOffersGoogleSignIn() {
        require(app.buttons["auth.prompt"])
        XCTAssertFalse(app.descendants(matching: .any)["mcp-status"].exists)
        openSettings()
        require(app.buttons["auth.signIn"])
        XCTAssertFalse(app.buttons["auth.signOut"].exists)
    }

    func testSignedInShowsAccountAndSignsOut() {
        launch(["-uitestSignedIn", "YES"])
        require(app.descendants(matching: .any)["mcp-status"])
        XCTAssertFalse(app.buttons["auth.prompt"].exists)
        waitFor("count.todo", toBe: "5")
        openSettings()
        waitFor("auth.account", toBe: "owner@example.com")
        app.buttons["auth.signOut"].firstMatch.click()
        require(app.buttons["auth.signIn"])
        XCTAssertFalse(app.descendants(matching: .any)["auth.account"].exists)
        require(app.buttons["auth.prompt"])
    }

    // macOS 27's XCUITest can't synthesize a drag that SwiftUI's DragGesture picks up (it fails on main too),
    // so this moves the task through the right-click menu, which lands in the same `setQuadrant`.
    func testMovingATaskToAnotherQuadrant() {
        app.buttons["nav.matrix"].firstMatch.click()
        let row = app.descendants(matching: .any)["matrix.task.Pay electricity bill"].firstMatch
        require(row)
        row.rightClick()
        let moveTo = app.menuItems["Move to"].firstMatch
        require(moveTo)
        moveTo.hover()
        let delegate = app.menuItems["Delegate"].firstMatch
        require(delegate)
        delegate.click()
        waitFor("matrix.count.do", toBe: "2")
        waitFor("matrix.count.delegate", toBe: "3")
    }

    func testNotesRenderMarkdownAndBacklinks() {
        app.buttons["nav.notes"].firstMatch.click()
        waitFor("count.notes", toBe: "4")
        require(app.descendants(matching: .any)["note.title"])
        // Headings and checklists render; no raw markdown reaches the screen.
        XCTAssertTrue(app.staticTexts["Storage & sync"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '##' OR label CONTAINS '- ['")).firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).containing(NSPredicate(format: "label BEGINSWITH 'Capture panel ergonomics'")).firstMatch.exists)
    }

    func testScratchpadTypesThenMovesToNotes() {
        app.buttons["nav.scratchpad"].firstMatch.click()
        let editor = app.textViews.firstMatch
        require(editor)
        // Opens ready to type: no click into the editor first.
        app.typeText("Pad idea\nsome **bold** text")
        XCTAssertTrue((editor.value as? String ?? "").contains("some **bold** text"))
        app.buttons["scratchpad.move"].firstMatch.click()
        XCTAssertEqual(editor.value as? String, "")
        app.buttons["nav.notes"].firstMatch.click()
        waitFor("count.notes", toBe: "5")
    }

    func testLibraryCardOpensItsDetail() {
        app.buttons["nav.library"].firstMatch.click()
        // The grid is lazy: filter to Text so the card is on screen whatever the window size.
        // The kind bar sits in the title bar's band, which XCUITest reports as not hittable; click its point instead.
        let text = app.buttons["library.kind.text"].firstMatch
        require(text)
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let card = app.descendants(matching: .any)["library.card.Ledger migration notes from Claude"].firstMatch
        require(card)
        card.click()
        require(app.descendants(matching: .any)["detail-panel"])
        waitFor("detail.title", toBe: "Ledger migration notes from Claude")
        require(app.descendants(matching: .any)["detail.text"])
        // The top bar's panel button closes a detail outside the Inbox; it sits in the title bar's band, so click its point.
        let panel = app.buttons["toolbar.inspector"].firstMatch
        require(panel)
        panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(app.descendants(matching: .any)["detail-panel"].waitForNonExistence(timeout: 5))
    }

    func testSavedItemMovesOutOfInbox() {
        app.descendants(matching: .any)["saved.“Ship the smallest thing that answers the question.”"].firstMatch.click()
        require(app.descendants(matching: .any)["detail-panel"])
        app.buttons["detail.file"].firstMatch.click()
        waitFor("count.saved", toBe: "3")
    }

    func testFileMenuOpensTheCapturePanel() {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Quick Capture Panel"].firstMatch.click()
        require(app.descendants(matching: .any)["capture-panel.input"])
    }

    func testCapturePanelSavesTheClipboardURL() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://example.com/nook-clip", forType: .string)
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Quick Capture Panel"].firstMatch.click()
        let field = app.textFields["capture-panel.input"]
        require(field)
        require(app.descendants(matching: .any)["capture-panel.clipboard"])
        // ↵ on the empty field saves the clipboard's link to the Inbox.
        field.typeText("\r")
        waitFor("count.saved", toBe: "5")
        XCTAssertTrue(app.descendants(matching: .any)["saved.https://example.com/nook-clip"].waitForExistence(timeout: 5))
    }

    func testCommandKOpensTheChosenNote() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        // Only the Ledger note's body has this; other notes mention its title.
        field.typeText("HDFC CSV")
        // Past the five capture rows to the match.
        for _ in 0..<5 { field.typeKey(.downArrow, modifierFlags: []) }
        field.typeText("\r")
        require(app.descendants(matching: .any)["notes"])
        waitFor("note.title", toBe: "Ledger March import")
    }

    func testRowKeysMoveTickOpenAndDelete() {
        waitFor("count.todo", toBe: "5")
        // ↓ highlights the first task, Space ticks it.
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        waitFor("count.todo", toBe: "4")
        waitFor("nav.matrix", toBe: "13")
        // ↵ opens the highlighted row's detail; ⌫ deletes it.
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        require(app.descendants(matching: .any)["detail-panel"])
        app.typeKey(.delete, modifierFlags: [])
        waitFor("count.todo", toBe: "3")
        XCTAssertTrue(app.descendants(matching: .any)["toast"].waitForExistence(timeout: 5))
    }

    func testGoAndItemMenus() {
        app.typeKey("2", modifierFlags: .command)
        require(app.descendants(matching: .any)["matrix"])
        let row = app.descendants(matching: .any)["matrix.task.Pay electricity bill"].firstMatch
        require(row)
        row.click()
        require(app.descendants(matching: .any)["detail-panel"])
        app.menuBars.menuBarItems["Item"].click()
        app.menuItems["Mark as Done"].firstMatch.click()
        waitFor("nav.matrix", toBe: "13")
        app.typeKey("3", modifierFlags: .command)
        require(app.descendants(matching: .any)["notes"])
        app.typeKey("1", modifierFlags: .command)
        require(app.descendants(matching: .any)["inbox"])
    }

    func testNotesSearchFiltersTheList() {
        app.buttons["nav.notes"].firstMatch.click()
        let search = app.textFields["notes.search"]
        require(search)
        search.click()
        search.typeText("hdfc")
        XCTAssertTrue(app.descendants(matching: .any)["note.Ledger March import"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["note.Nook data model"].waitForNonExistence(timeout: 5))
        require(app.buttons["notes.new"])
    }
}
