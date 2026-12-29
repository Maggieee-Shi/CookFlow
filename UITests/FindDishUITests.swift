import XCTest

/// Round 3's main flow: ask for a dish, check the recipe, swap what's missing, add it to
/// tonight, and see what has to start the day before. Keeps a screenshot of each screen.
@MainActor
final class FindDishUITests: XCTestCase {
    private let app = XCUIApplication()

    func testAskForADishSwapAnIngredientAndPlanIt() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        app.launch()

        // The app opens on Cook. A sentence works as well as a name.
        XCTAssertTrue(app.staticTexts["What do you want to cook today?"].waitForExistence(timeout: 10))
        keepScreenshot("1 cook")
        let field = app.textFields["dishField"]
        tap(field)
        field.typeText("I want to cook crying tiger\n")

        let starter = button(containing: "Crying tiger")
        XCTAssertTrue(starter.waitForExistence(timeout: 10))
        XCTAssertTrue(button(containing: "Search the web").exists)
        keepScreenshot("2 search")
        starter.tap()

        // Check it, and swap the tamarind.
        XCTAssertTrue(app.navigationBars["Does this look right?"].waitForExistence(timeout: 10))
        keepScreenshot("3 check")
        tap(app.buttons["Swap Tamarind paste"])
        XCTAssertTrue(app.staticTexts["No Tamarind paste?"].waitForExistence(timeout: 5))
        keepScreenshot("4 swap")
        tap(app.buttons["Use this"])
        XCTAssertTrue(element(containing: "Instead of 1 tbsp Tamarind paste").waitForExistence(timeout: 5))
        keepScreenshot("5 swapped")
        app.swipeUp()
        keepScreenshot("6 steps")
        tap(app.buttons["Add to tonight"])

        // The steak needs a night in the fridge, so the app asks before planning.
        tap(app.tabBars.buttons["Cook"])
        XCTAssertTrue(element(containing: "Start ahead: ").waitForExistence(timeout: 10))
        keepScreenshot("7 do ahead")
        tap(button(containing: "Use the quick version"))
        XCTAssertTrue(app.buttons["Change what you did ahead for Crying tiger steak"].waitForExistence(timeout: 5))
        keepScreenshot("8 quick version")

        // The shopping list has the swap, not the tamarind.
        tap(app.tabBars.buttons["Plan"])
        XCTAssertTrue(element(containing: "Lime juice").waitForExistence(timeout: 5))
        keepScreenshot("9 plan")
        tap(app.tabBars.buttons["Recipes"])
        XCTAssertTrue(element(containing: "Crying tiger steak").waitForExistence(timeout: 5))
    }

    /// Chinese, dark mode and large text on the same screens.
    func testAskInChineseWithLargeText() {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(zh-Hans)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        let field = app.textFields["dishField"]
        tap(field)
        keepScreenshot("zh 1 cook")
        field.typeText("我想做鸡肉炒饭\n")
        tap(button(containing: "鸡肉炒饭"))
        XCTAssertTrue(app.navigationBars["这个对吗？"].waitForExistence(timeout: 10))
        keepScreenshot("zh 2 check")
        tap(app.buttons["替换蚝油"])
        XCTAssertTrue(element(containing: "海鲜酱").waitForExistence(timeout: 5))
        keepScreenshot("zh 3 swap")
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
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
