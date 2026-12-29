import CookFlowCore
import Foundation
import Observation

/// The language on screen. Changing it redraws the app from the start, so nothing stays
/// in the old one.
@MainActor
@Observable
final class LanguageSetting {
    private(set) var current = AppLanguage.current
    /// The cook typed in the other language and chose to stay in this one.
    var keepsCurrent: Bool { didSet { defaults.set(keepsCurrent, forKey: Self.keepsKey) } }
    @ObservationIgnored private var waitingWords: String?
    @ObservationIgnored private let defaults: UserDefaults
    private static let keepsKey = "cookflow.keepsLanguage"

    init(defaults: UserDefaults = UITestMode.isOn ? UserDefaults(suiteName: UUID().uuidString) ?? .standard : .standard) {
        self.defaults = defaults
        keepsCurrent = defaults.bool(forKey: Self.keepsKey)
        // An iPhone in a third language: iOS's own texts in the app (permission questions)
        // follow the app from the next launch.
        let opened = Bundle.main.preferredLocalizations.first ?? "en"
        if !UITestMode.isOn, !opened.hasPrefix("en"), !opened.hasPrefix("zh") { AppLanguage.use(current, defaults: defaults) }
    }

    /// `words`: a search to go on with once the app is in the new language.
    func use(_ language: AppLanguage, thenFind words: String? = nil) {
        waitingWords = words
        keepsCurrent = false
        AppLanguage.use(language, defaults: defaults)
        current = language
    }

    func takeWaitingWords() -> String? {
        defer { waitingWords = nil }
        return waitingWords
    }
}
