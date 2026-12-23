import XCTest

/// Plans and cooks in another language, to catch text that is missing or doesn't fit.
/// German has the longest words. Others: TEST_RUNNER_LANGUAGES="ja,zh-Hans" xcodebuild test …
@MainActor
final class LanguageUITests: XCTestCase {
    private struct Catalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization]? }
        struct Localization: Decodable { let stringUnit: Unit? }
        struct Unit: Decodable { let value: String }
        let strings: [String: Entry]
    }

    private let app = XCUIApplication()

    func testCookInAnotherLanguage() throws {
        continueAfterFailure = false
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../App/Localizable.xcstrings")
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
        for language in (ProcessInfo.processInfo.environment["LANGUAGES"] ?? "de").split(separator: ",").map(String.init) {
            try cook(in: language) { english in try language == "en" ? english : XCTUnwrap(catalog.strings[english]?.localizations?[language]?.stringUnit?.value, english) }
        }
    }

    private func cook(in language: String, text: (String) throws -> String) throws {
        app.launchArguments = ["-uiTesting", "-uiTestingSamples", "-AppleLanguages", "(\(language))"]
        app.launch()
        tap(app.tabBars.buttons[try text("Plan")])
        tap(app.buttons[try text("Select all")])
        keepScreenshot("1 \(language) shopping")
        tap(app.buttons[try text("Send %lld items to %@").replacing("%1$lld", with: "9").replacing("%lld", with: "9")
            .replacing("%2$@", with: text("Reminders")).replacing("%@", with: text("Reminders"))])
        tap(app.buttons[try text("Next: choose when to eat")])
        XCTAssertTrue(app.staticTexts[try text("When do you want to eat?")].waitForExistence(timeout: 5))
        keepScreenshot("2 \(language) when to eat")
        tap(app.buttons[try text("Start cooking now")])
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        keepScreenshot("3 \(language) cooking")
        tap(app.buttons[try text("Choose a voice")])
        XCTAssertTrue(app.staticTexts[try text("Tap a voice to hear it.")].waitForExistence(timeout: 5))
        keepScreenshot("4 \(language) voice")
        app.terminate()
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
