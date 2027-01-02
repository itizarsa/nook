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

    /// Waits until `el` stops moving, so a point click doesn't land mid-transition.
    func waitUntilStill(_ el: XCUIElement) {
        var last = el.frame
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            if el.frame == last { return }
            last = el.frame
        }
    }

    /// Clicks a peek bar button at its point: XCUITest can report these buttons as not hittable, and then `click()` fails.
    func clickPeekButton(_ id: String) {
        let button = app.buttons[id].firstMatch
        require(button)
        waitUntilStill(button)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    func testInboxShowsSeededGroups() {
        for (id, count) in [("todo", "5"), ("saved", "4")] {
            XCTAssertTrue(app.staticTexts["section.\(id)"].waitForExistence(timeout: 5), id)
            waitFor("count.\(id)", toBe: count)
        }
        waitFor("nav.matrix", toBe: "14")
        XCTAssertTrue(app.descendants(matching: .any)["today-card"].exists)
        XCTAssertTrue(app.buttons["capture-pill"].exists)
    }

    func testTickingDoTaskUpdatesCounts() {
        app.buttons["check.Pay electricity bill"].firstMatch.click()
        waitFor("nav.matrix", toBe: "13")
        waitFor("nav.inbox", toBe: "8")
    }

    /// The card's field is a multi-line text field, which XCUITest may report as a text view.
    func captureField(_ id: String = "capture") -> XCUIElement {
        let field = app.descendants(matching: .any)["\(id).input"].firstMatch
        require(field)
        return field
    }

    func testCapturePillCapturesToInbox() {
        app.buttons["capture-pill"].firstMatch.click()
        let field = captureField()
        field.typeText("Buy oat milk\r")
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        waitFor("count.saved", toBe: "5")
        XCTAssertTrue(app.descendants(matching: .any)["saved.Buy oat milk"].waitForExistence(timeout: 5))
    }

    func testCaptureCardFollowsThePageAndKeepsADraft() {
        app.buttons["nav.matrix"].firstMatch.click()
        XCTAssertFalse(app.buttons["capture-pill"].exists)
        app.typeKey("n", modifierFlags: .command)
        captureField().typeText("Order roof felt")
        XCTAssertEqual(app.buttons["capture.save"].firstMatch.label, "Add task")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["capture.save"].waitForNonExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        captureField().typeText("\r")
        require(app.descendants(matching: .any)["matrix.task.Order roof felt"])
    }

    func testCaptureCardOpensOverAPeek() {
        app.descendants(matching: .any)["task.Pay electricity bill"].firstMatch.click()
        require(app.descendants(matching: .any)["peek"])
        app.typeKey("n", modifierFlags: .command)
        _ = captureField()
        // ⌘2 picks the card's Plan chip rather than moving the open task; esc closes the card alone.
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.buttons["capture.plan"].firstMatch.isSelected)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["capture.save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["peek"].exists)
    }

    func testCaptureCardBangDoAddsTaskInDo() {
        app.typeKey("n", modifierFlags: .command)
        let field = captureField()
        field.typeText("Call the plumber !do\r")
        waitFor("nav.matrix", toBe: "15")
        XCTAssertTrue(app.descendants(matching: .any)["task.Call the plumber"].waitForExistence(timeout: 5))
    }

    func testCommandKCreatesANote() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        field.typeText("Groceries for the week")
        require(app.descendants(matching: .any)["palette.row.Create note “Groceries for the week”"])
        // On the Inbox, capturing comes first and the note second.
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeText("\r")
        require(app.descendants(matching: .any)["page"])
        waitFor("note.title", toBe: "Groceries for the week")
        waitFor("nav.notes", toBe: "7")
    }

    func testPeekStepsExpandsAndGoesBack() {
        let row = app.descendants(matching: .any)["task.Renew itizarsa.dev domain"].firstMatch
        require(row)
        row.click()
        require(app.descendants(matching: .any)["peek"])
        waitFor("peek.position", toBe: "1 of 9")
        app.buttons["peek.next"].firstMatch.click()
        waitFor("peek.position", toBe: "2 of 9")
        clickPeekButton("peek.expand")
        require(app.descendants(matching: .any)["page"])
        XCTAssertFalse(app.buttons["capture-pill"].exists)
        app.typeKey("[", modifierFlags: .command)
        require(app.descendants(matching: .any)["inbox"])
        XCTAssertTrue(app.descendants(matching: .any)["page"].waitForNonExistence(timeout: 5))
    }

    func testCommandKAddsATaskOnTasks() {
        app.buttons["nav.matrix"].firstMatch.click()
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        field.typeText("Order roof felt\r")
        require(app.descendants(matching: .any)["matrix.task.Order roof felt"])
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
        require(app.buttons["menu.Pick a date and time"])
        app.buttons["menu.Tomorrow"].firstMatch.click()
        require(app.buttons["detail.schedule.clear"])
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

    // macOS 27's XCUITest can't synthesize a drag that SwiftUI's DragGesture picks up, so this moves the task with
    // the strip's quadrant menu, which lands in the same `setQuadrant`.
    func testMovingATaskToAnotherQuadrant() {
        app.buttons["nav.matrix"].firstMatch.click()
        let row = app.descendants(matching: .any)["matrix.task.Pay electricity bill"].firstMatch
        require(row)
        row.click()
        let quadrant = app.buttons["detail.quadrant"].firstMatch
        require(quadrant)
        quadrant.click()
        let delegate = app.buttons["menu.Delegate"].firstMatch
        require(delegate)
        delegate.click()
        waitFor("matrix.count.do", toBe: "2")
        waitFor("matrix.count.delegate", toBe: "3")
        // While a task is open ⌘1–4 are its quadrants, not the Go menu's screens.
        app.typeKey("1", modifierFlags: .command)
        waitFor("matrix.count.do", toBe: "3")
        waitFor("matrix.count.delegate", toBe: "2")
    }

    func testNotesRenderMarkdownAndBacklinks() {
        app.buttons["nav.notes"].firstMatch.click()
        // Four notes and the two Library text entries, which read as notes now.
        waitFor("nav.notes", toBe: "6")
        let card = app.descendants(matching: .any)["note.Nook data model"].firstMatch
        require(card)
        card.click()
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
        waitFor("nav.notes", toBe: "7")
    }

    func testLibraryCardOpensItsDetail() {
        app.buttons["nav.library"].firstMatch.click()
        // No Text kind: the Library is links, images and videos.
        XCTAssertFalse(app.buttons["library.kind.text"].exists)
        // The grid is lazy: filter to Links so the card is on screen whatever the window size.
        // The kind bar sits in the title bar's band, which XCUITest reports as not hittable; click its point instead.
        let links = app.buttons["library.kind.link"].firstMatch
        require(links)
        links.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let card = app.descendants(matching: .any)["library.card.Rules of Durable Objects"].firstMatch
        require(card)
        card.click()
        require(app.descendants(matching: .any)["peek"])
        waitFor("detail.title", toBe: "Rules of Durable Objects")
        clickPeekButton("peek.close")
        XCTAssertTrue(app.descendants(matching: .any)["peek"].waitForNonExistence(timeout: 5))
    }

    func testSavedItemMovesOutOfInbox() {
        // Saved only, so the row sits near the top rather than under the capture pill. The scope bar is in the title
        // bar's band, which XCUITest reports as not hittable; click its point.
        let saved = app.buttons["scope.saved"].firstMatch
        require(saved)
        saved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        app.descendants(matching: .any)["saved.“Ship the smallest thing that answers the question.”"].firstMatch.click()
        // A text item opens in the note view; Move out of Inbox is in the peek's bar.
        require(app.descendants(matching: .any)["peek"])
        // XCUITest reports this peek button as not hittable and fails scrolling the peek to it; once the peek has
        // slid in, click its point instead.
        let file = app.buttons["detail.file"].firstMatch
        require(file)
        waitUntilStill(file)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        waitFor("count.saved", toBe: "3")
        // The peek moves on to the next item, so a pass through the Inbox needs no reopening.
        waitFor("peek.position", toBe: "3 of 3")
    }

    func testEMovesTheRowOutOfInbox() {
        let saved = app.buttons["scope.saved"].firstMatch
        require(saved)
        saved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey("e", modifierFlags: [])
        waitFor("count.saved", toBe: "3")
        app.typeKey("z", modifierFlags: .command)
        waitFor("count.saved", toBe: "4")
    }

    func testMoveAllSavedOutAndUndo() {
        let all = app.buttons["saved.moveAll"].firstMatch
        require(all)
        all.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        waitFor("count.saved", toBe: "0")
        let undo = app.buttons["toast.undo"].firstMatch
        require(undo)
        undo.click()
        waitFor("count.saved", toBe: "4")
    }

    func testCommandClickSelectsRowsAndMovesThemOut() {
        let saved = app.buttons["scope.saved"].firstMatch
        require(saved)
        saved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let a = app.descendants(matching: .any)["saved.Rules of Durable Objects"].firstMatch
        let b = app.descendants(matching: .any)["saved.Whiteboard: inbox triage flow"].firstMatch
        require(a)
        XCUIElement.perform(withKeyModifiers: .command) {
            a.click()
            b.click()
        }
        // A ⌘-click picks rather than opening the peek.
        XCTAssertFalse(app.descendants(matching: .any)["peek"].exists)
        let move = app.buttons["selection.moveOut"].firstMatch
        require(move)
        waitUntilStill(move)
        move.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        waitFor("count.saved", toBe: "2")
        XCTAssertTrue(move.waitForNonExistence(timeout: 5))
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
        let field = captureField("capture-panel")
        // ↵ on the empty field saves the clipboard's link to the Inbox.
        field.typeText("\r")
        waitFor("count.saved", toBe: "5")
        XCTAssertTrue(app.descendants(matching: .any)["saved.https://example.com/nook-clip"].waitForExistence(timeout: 5))
    }

    func testCapturePanelBangDoAddsATaskInDo() {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Quick Capture Panel"].firstMatch.click()
        let field = captureField("capture-panel")
        field.typeText("Call the bank !do\r")
        waitFor("nav.matrix", toBe: "15")
        XCTAssertFalse(field.waitForExistence(timeout: 1) && field.isHittable, "the panel closes after ↵")
    }

    func testRightClickOpensTheCustomMenu() {
        let row = app.descendants(matching: .any)["task.Pay electricity bill"].firstMatch
        require(row)
        row.rightClick()
        // A button with a `menu.` id only exists in the custom panel, never in the system menu.
        let done = app.buttons["menu.Mark as Done"].firstMatch
        require(done)
        require(app.buttons["menu.Delete"])
        let shot = XCTAttachment(screenshot: app.descendants(matching: .any)["item-menu"].firstMatch.screenshot())
        shot.name = "item-menu"
        shot.lifetime = .keepAlways
        add(shot)
        // esc closes it.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        row.rightClick()
        require(done)
        done.click()
        waitFor("nav.matrix", toBe: "13")
    }

    func testLinkPeekKeepsLinkActionsByTheLink() {
        let saved = app.buttons["scope.saved"].firstMatch
        require(saved)
        saved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        app.descendants(matching: .any)["saved.Rules of Durable Objects"].firstMatch.click()
        require(app.descendants(matching: .any)["detail-panel"])
        for id in ["detail.url", "detail.open", "detail.copy", "detail.file", "detail.delete"] {
            require(app.descendants(matching: .any)[id])
        }
        let more = app.buttons["detail.more"].firstMatch
        require(more)
        waitUntilStill(more)
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        require(app.buttons["menu.Refresh preview"])
        app.buttons["menu.Edit URL"].firstMatch.click()
        require(app.textFields["detail.url.field"])
    }

    func testCommandKOpensTheChosenNote() {
        app.typeKey("k", modifierFlags: .command)
        let field = app.textFields["palette.input"]
        require(field)
        // Only the Ledger note's body has this; other notes mention its title.
        field.typeText("HDFC CSV")
        // No title has it, so the two create rows come first and the match after them.
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeText("\r")
        require(app.descendants(matching: .any)["page"])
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
        require(app.descendants(matching: .any)["scratchpad.move"])
        app.typeKey("3", modifierFlags: .command)
        require(app.descendants(matching: .any)["matrix"])
        let row = app.descendants(matching: .any)["matrix.task.Pay electricity bill"].firstMatch
        require(row)
        row.click()
        require(app.descendants(matching: .any)["detail-panel"])
        app.menuBars.menuBarItems["Item"].click()
        app.menuItems["Mark as Done"].firstMatch.click()
        waitFor("nav.matrix", toBe: "13")
        // An open task takes ⌘1–4, so close it first.
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.descendants(matching: .any)["peek"].waitForNonExistence(timeout: 5))
        app.typeKey("4", modifierFlags: .command)
        require(app.descendants(matching: .any)["notes"])
        app.typeKey("1", modifierFlags: .command)
        require(app.descendants(matching: .any)["inbox"])
    }

    func testNotesGridOpensANotePageAndBack() {
        app.buttons["nav.notes"].firstMatch.click()
        require(app.buttons["notes.new"])
        let card = app.descendants(matching: .any)["note.Ledger March import"].firstMatch
        require(card)
        card.click()
        require(app.descendants(matching: .any)["page"])
        waitFor("note.title", toBe: "Ledger March import")
        // The back button sits in the title bar's band, which XCUITest reports as not hittable; click its point.
        let back = app.buttons["page.back"].firstMatch
        require(back)
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        require(app.descendants(matching: .any)["notes"])
    }
}
