import XCTest

/// The main flow from the spec, end to end on a fresh install:
/// capture (pasted text) → save → plan tonight → start cooking → first step.
@MainActor
final class MainFlowUITests: XCTestCase {
    private let recipe = """
        Garlic greens
        400 g bok choy
        3 cloves garlic
        1. Wash the greens and slice the garlic, 5 minutes.
        2. Stir-fry the garlic, then the greens, about 3 min.
        """

    override func setUp() {
        continueAfterFailure = false
    }

    func testCaptureSavePlanAndCookFirstStep() {
        let app = XCUIApplication()
        // DEBUG-only: empty in-memory store, Apple Intelligence treated as off.
        app.launchArguments = ["-uiTesting"]
        app.launch()

        // Capture: paste the recipe as text.
        tap(app.tabBars.buttons["Recipes"])
        tap(app.buttons["Add your first recipe"])
        let text = app.textViews["Recipe text or link"]
        tap(text)
        text.typeText(recipe)
        tap(app.buttons["Read recipe"])

        // Review the draft and save it.
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), "The recipe editor didn't open")
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", "Garlic greens")).firstMatch.exists,
                      "The title wasn't read from the first line")
        tap(save)
        XCTAssertTrue(element(in: app, containing: "Garlic greens").waitForExistence(timeout: 10),
                      "The saved recipe isn't in the library")

        // Plan: add it to tonight.
        tap(app.tabBars.buttons["Plan"])
        tap(app.buttons["Add dishes"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Garlic greens")).firstMatch)
        tap(app.buttons["Done"])
        XCTAssertTrue(app.staticTexts["Tonight · 1 dish"].waitForExistence(timeout: 10), "Tonight's plan doesn't list the dish")

        // Cook: start now and land on the first step.
        tap(app.tabBars.buttons["Cook"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Start cooking")).firstMatch)
        allowNotificationsIfAsked()
        let firstStep = element(in: app, containing: "Step 1 of 2, Garlic greens. Wash the greens and slice the garlic")
        XCTAssertTrue(firstStep.waitForExistence(timeout: 10), "Cooking mode didn't open on the first step")
        XCTAssertTrue(app.buttons["Done, next step"].exists)
    }

    // MARK: - Helpers

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        element.tap()
    }

    private func element(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Cooking asks once for permission to post step-timer notifications.
    private func allowNotificationsIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
    }
}
