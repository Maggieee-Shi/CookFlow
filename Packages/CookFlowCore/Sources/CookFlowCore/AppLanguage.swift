import Foundation
import Synchronization

/// The language CookFlow is shown in: English or Chinese, whatever the iPhone's language
/// is. It can change while the app is open, so texts come from here and not from the
/// language iOS picked at launch.
public enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    /// As written in mainland China.
    case chinese = "zh-Hans"

    private static let state = Mutex(
        // Any Chinese iPhone, Traditional too, starts in Chinese.
        AppLanguage(localization: Locale.preferredLanguages.first?.hasPrefix("zh") ?? false ? "zh" : Bundle.main.preferredLocalizations.first ?? "en")
    )

    public static var current: AppLanguage { state.withLock { $0 } }

    /// Changes the language now, and keeps it for the next launch.
    public static func use(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        state.withLock { $0 = language }
        // The same setting as Settings › CookFlow › Language, so iOS's own texts follow
        // from the next launch.
        let others = Locale.preferredLanguages.filter { AppLanguage(localization: $0) != language }
        defaults.set([language.rawValue] + others, forKey: "AppleLanguages")
    }

    public init(localization: String) { self = localization.hasPrefix("zh") ? .chinese : .english }

    public var isChinese: Bool { self == .chinese }
    public var other: AppLanguage { isChinese ? .english : .chinese }

    /// Dates and numbers in this language, the way the cook's region writes them.
    public var locale: Locale { Locale(identifier: "\(rawValue)_\(Locale.current.region?.identifier ?? "US")") }

    /// This language's texts. Without them (package tests) everything stays in English.
    public var bundle: Bundle { Bundle.main.path(forResource: rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main }

    /// The language something was typed in: Chinese characters or plain English letters.
    /// Nil for anything else, such as Japanese, Korean or "phở".
    public static func typed(_ text: String) -> AppLanguage? {
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        guard !letters.isEmpty else { return nil }
        if letters.contains(where: { (0x3040...0x30FF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }) { return nil }
        if letters.contains(where: { (0x3400...0x9FFF).contains($0.value) }) { return .chinese }
        return letters.count >= 3 && letters.allSatisfy(\.isASCII) ? .english : nil
    }

    /// Simplified characters in the Chinese app. Other text is unchanged.
    public func inOwnCharacters(_ text: String) -> String { isChinese ? Self.simplified(text) : text }

    /// Written in the characters of Taiwan and Hong Kong.
    public static func isTraditional(_ text: String) -> Bool {
        zip(text, simplified(text)).count { $0 != $1 } * 20 > text.count
    }

    private static func simplified(_ text: String) -> String { text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text }
}

extension String {
    /// A text in the app's language. Takes the place of Foundation's version of the same
    /// call, which only knows the language the app was opened in.
    public init(localized key: String.LocalizationValue) {
        self.init(localized: key, table: nil, bundle: AppLanguage.current.bundle, locale: AppLanguage.current.locale, comment: nil)
    }
}
