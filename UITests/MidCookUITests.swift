import XCTest

/// Going back to Cook while a meal is on the stove: it shows what is cooking, asks what
/// to do with another dish, and can be stopped.
@MainActor
final class MidCookUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    func testAddDishThenStop() {
        app.launchArguments = ["-uiTesting", "-uiTestingSamples", "-AppleLanguages", "(en)"]
        app.launch()
        startCooking()
        tap(app.buttons["Back to timeline"])
        XCTAssertTrue(app.staticTexts["Cooking now"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back to cooking"].exists)
        XCTAssertTrue(app.staticTexts["Cooking now"].isHittable, "Cook should show the meal at the top")
        XCTAssertFalse(app.staticTexts["When do you want to eat?"].exists)
        keep("1 cooking now")

        // Another dish: asked first, then added to the same meal.
        ask("crying tiger")
        addToTonight()
        XCTAssertTrue(app.alerts["You're already cooking"].waitForExistence(timeout: 5))
        keep("2 already cooking")
        tap(app.alerts.buttons["Add to this meal"])
        XCTAssertTrue(app.staticTexts["Cooking now"].waitForExistence(timeout: 5), "Adding to the meal should stay on Cook")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Crying tiger'")).firstMatch.waitForExistence(timeout: 5))
        keep("3 joined")

        // Four dishes now, so a fifth can only start a new meal.
        ask("mapo tofu")
        addToTonight()
        XCTAssertTrue(app.alerts["You're already cooking"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.buttons["Add to this meal"].exists)
        keep("4 full")
        tap(app.alerts.buttons["Stop it and start new"])
        XCTAssertTrue(app.staticTexts["Tonight · 1 dish"].waitForExistence(timeout: 5))

        // Cook that one, then stop from cooking mode.
        tap(app.tabBars.buttons["Cook"])
        startCooking()
        // The Cook tab behind cooking mode has one too, so take the one in front.
        var stop: XCUIElement? { app.buttons.matching(identifier: "Stop cooking").allElementsBoundByIndex.first(where: \.isHittable) }
        for _ in 0..<4 where stop == nil { app.swipeUp() }
        keep("5 stop in cooking mode")
        stop?.tap()
        XCTAssertTrue(app.alerts["Stop cooking?"].waitForExistence(timeout: 5))
        keep("6 stop?")
        tap(app.alerts.buttons["Stop cooking"])
        XCTAssertTrue(app.staticTexts["What do you want to cook today?"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Cooking now"].exists)
        keep("7 start again")
    }

    func testStopFromCookInChinese() {
        app.launchArguments = ["-uiTesting", "-uiTestingSamples", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        startCooking("现在开始")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS '时间线' OR label CONTAINS '时间轴'")).firstMatch)
        XCTAssertTrue(app.staticTexts["正在做"].waitForExistence(timeout: 5))
        keep("8 Chinese")
        tap(app.buttons["停止做饭"])
        tap(app.alerts.buttons["停止做饭"])
        XCTAssertTrue(app.staticTexts["正在做"].waitForNonExistence(timeout: 5))
    }

    private func startCooking(_ title: String = "Start cooking") {
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        for _ in 0..<5 where !start.isHittable { app.swipeUp() }
        start.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons.element(boundBy: 1)
        if allow.waitForExistence(timeout: 3) { allow.tap() }
    }

    private func ask(_ dish: String) {
        let field = app.textFields["dishField"]
        for _ in 0..<4 where !field.isHittable { app.swipeUp() }
        tap(field)
        field.typeText(dish + "\n")
    }

    private func addToTonight() {
        let add = app.buttons["Add to tonight"]
        XCTAssertTrue(add.waitForExistence(timeout: 20), "The recipe check didn't open")
        for _ in 0..<12 where !add.isHittable { app.swipeUp(velocity: .fast) }
        add.tap()
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
