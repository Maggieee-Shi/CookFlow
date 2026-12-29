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

        // Nothing to choose: it goes to the recipe by itself.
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

        // Straight to Plan, and from there to Cook, which knows there is a plan now.
        tap(app.buttons["Start cooking"])
        XCTAssertTrue(app.staticTexts["Anything else to add?"].waitForExistence(timeout: 5))

        // The steak needs a night in the fridge, so the app asks before planning.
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
        XCTAssertTrue(app.navigationBars["这个对吗？"].waitForExistence(timeout: 10))
        keepScreenshot("zh 2 check")
        tap(app.buttons["替换蚝油"])
        XCTAssertTrue(element(containing: "海鲜酱").waitForExistence(timeout: 5))
        keepScreenshot("zh 3 swap")
    }

    /// Two dishes in one sentence, typed in Chinese while the app is in English: it offers
    /// to switch, checks both, and everything is Chinese from then on.
    func testTwoDishesSwitchLanguage() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        app.launch()
        let field = app.textFields["dishField"]
        tap(field)
        field.typeText("我想吃鸡肉炒饭和麻婆豆腐\n")
        XCTAssertTrue(app.alerts["要把 CookFlow 换成中文吗？"].waitForExistence(timeout: 10))
        keepScreenshot("lang 1 question")
        app.alerts.buttons["换成中文"].tap()
        XCTAssertTrue(app.navigationBars["这个对吗？"].waitForExistence(timeout: 10))
        XCTAssertTrue(element(containing: "后面还有 1 道菜").exists)
        keepScreenshot("lang 2 first dish")
        tap(app.buttons["加入今晚"])
        XCTAssertTrue(element(containing: "麻婆豆腐").waitForExistence(timeout: 10))
        keepScreenshot("lang 3 second dish")
        tap(app.buttons["加入今晚"])
        keepScreenshot("lang 4 plan")
        tap(app.buttons["开始做饭"])
        XCTAssertTrue(app.staticTexts["还想加别的菜吗？"].waitForExistence(timeout: 5))
        keepScreenshot("lang 5 cook")
        tap(app.buttons["language"])
        XCTAssertTrue(app.staticTexts["Anything else to add?"].waitForExistence(timeout: 5))
        keepScreenshot("lang 6 english")
    }

    /// No web and no AI: one dish is found, the other says why not, and the cook goes on.
    func testOneDishNotFound() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        app.launch()
        let field = app.textFields["dishField"]
        tap(field)
        field.typeText("chicken fried rice and moon soup\n")
        XCTAssertTrue(app.buttons["Go on without it"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Finding your 2 dishes"].exists)
        XCTAssertTrue(app.buttons["Try again"].exists)
        XCTAssertTrue(app.buttons["It's one dish"].exists)
        keepScreenshot("one not found")
        tap(app.buttons["Go on without it"])
        XCTAssertTrue(app.navigationBars["Does this look right?"].waitForExistence(timeout: 10))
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
