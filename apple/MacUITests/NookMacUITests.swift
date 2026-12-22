import XCTest

/// End-to-end checks of the Mac app on the seeded sample data (`-uitest`: fresh in-memory database).
/// XCUITest rather than e2e's desktop engine: that engine needs Accessibility and Screen Recording
/// grants that hosted GitHub macOS runners don't give.
final class NookMacUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // Pairs only: a stray argument is taken as a file to open, and then no window opens.
        app.launchArguments = ["-uitest", "YES", "-ApplePersistenceIgnoreState", "YES"]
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
        for (id, count) in [("needs", "2"), ("todo", "5"), ("saved", "4"), ("answered", "2")] {
            XCTAssertTrue(app.staticTexts["section.\(id)"].waitForExistence(timeout: 5), id)
            waitFor("count.\(id)", toBe: count)
        }
        waitFor("pill.needs", toBe: "2 agents")
        waitFor("pill.todo", toBe: "3 tasks")
        XCTAssertTrue(app.descendants(matching: .any)["today-panel"].exists)
    }

    func testAnsweringMovesQuestionToAnswered() {
        app.buttons["choice.Before"].firstMatch.click()
        waitFor("count.needs", toBe: "1")
        waitFor("count.answered", toBe: "3")
        XCTAssertTrue(app.descendants(matching: .any)["answered.Migrate the ledger categories table before or after the March import?"].waitForExistence(timeout: 5))
    }

    func testTickingDoTaskUpdatesCounts() {
        app.buttons["check.Pay electricity bill"].firstMatch.click()
        waitFor("pill.todo", toBe: "2 tasks")
        waitFor("nav.quadrant.do", toBe: "2")
        waitFor("nav.inbox", toBe: "10")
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
        waitFor("pill.todo", toBe: "4 tasks")
        XCTAssertTrue(app.descendants(matching: .any)["task.Call the plumber"].waitForExistence(timeout: 5))
    }
}
