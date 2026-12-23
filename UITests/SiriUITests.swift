import XCTest

/// Asks the simulator's real Siri for each phrase and keeps two screenshots of the answer.
/// Depends on Siri's servers, so it only runs when asked:
/// TEST_RUNNER_SIRI=1 xcodebuild test … -only-testing:CookFlowUITests/SiriUITests
@MainActor
final class SiriUITests: XCTestCase {
    func testPhrases() throws {
        let asked = ProcessInfo.processInfo.environment["SIRI"] ?? ""
        try XCTSkipIf(asked.isEmpty, "Set TEST_RUNNER_SIRI=1, or to phrases separated by |, to ask Siri")
        let phrases = asked == "1" ? ["Next step in CookFlow", "What's next in CookFlow", "I'm done in cook flow"] : asked.split(separator: "|").map(String.init)
        XCUIApplication().launch()
        sleep(20) // Siri learns an app's phrases some seconds after it is installed.
        XCUIDevice.shared.press(.home)
        for (index, phrase) in phrases.enumerated() {
            XCUIDevice.shared.siriService.activate(voiceRecognitionText: phrase)
            for moment in ["a", "b"] {
                sleep(3)
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                shot.name = "\(index)\(moment) \(phrase)"
                shot.lifetime = .keepAlways
                add(shot)
            }
            sleep(5) // Let Siri close by itself.
            XCUIDevice.shared.press(.home)
        }
    }
}
