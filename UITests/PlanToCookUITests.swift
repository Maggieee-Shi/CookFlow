import XCTest

/// Shopping by ticking, choosing when to eat, the start reminder, changing a timer and
/// hands-free mode, on tonight's three sample dishes. Keeps a screenshot of each screen.
@MainActor
final class PlanToCookUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testShopChooseTimeAndCookHandsFree() {
        app.launchArguments = ["-uiTesting", "-uiTestingSamples"]
        app.launch()

        // Shopping: nothing ticked, so cooking is next.
        tap(app.tabBars.buttons["Plan"])
        XCTAssertTrue(app.staticTexts["Tick what you need to buy"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Start cooking"].exists)
        XCTAssertFalse(button(beginning: "Send ").exists)
        keepScreenshot("1 shopping total")
        tap(app.buttons["Select all"])
        let send = button(beginning: "Send ")
        XCTAssertTrue(send.waitForExistence(timeout: 5) && send.isEnabled)
        tap(app.buttons["By dish"])
        XCTAssertTrue(app.buttons["Clear"].exists)
        keepScreenshot("2 shopping by dish")
        tap(send)
        tap(app.buttons["Start cooking"])
        XCTAssertTrue(app.staticTexts["Anything else to add?"].waitForExistence(timeout: 5))

        // When to eat: ASAP first, then a time with a reminder.
        XCTAssertTrue(app.staticTexts["When do you want to eat?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Start cooking now"].exists)
        keepScreenshot("3 asap")
        tap(app.buttons["Eat at"])
        keepScreenshot("4 eat at")
        let remind = app.switches.firstMatch
        if remind.waitForExistence(timeout: 3) {
            remind.switches.firstMatch.tap()
            XCTAssertTrue(app.switches.matching(NSPredicate(format: "value == '1'")).firstMatch.waitForExistence(timeout: 5), "The reminder didn't turn on")
            keepScreenshot("5 reminder on")
        }
        tap(app.buttons["ASAP"])

        // Cook: change the timer, then go hands-free.
        tap(app.buttons["Start cooking now"])
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        tap(app.buttons["Change time"])
        tap(app.buttons["Add 5 minutes"])
        XCTAssertTrue(app.buttons["End now"].exists)
        keepScreenshot("6 change timer")
        tap(app.buttons["End now"])
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        keepScreenshot("7 ended with undo")
        tap(app.buttons["Undo"])
        tap(app.buttons["Go hands-free"])
        XCTAssertTrue(app.buttons["Turn off hands-free"].waitForExistence(timeout: 5))
        keepScreenshot("8 hands-free")
    }

    private func button(beginning text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func keepScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
