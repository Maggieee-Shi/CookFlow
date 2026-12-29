import Foundation
import Synchronization

/// The language CookFlow is shown in: English or Chinese, whatever the iPhone's language
/// is. It can change while the app is open, so texts come from here and not from the
/// language iOS picked at launch.
public enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"

    private static let state = Mutex(AppLanguage(localization: Bundle.main.preferredLocalizations.first ?? "en"))

    public static var current: AppLanguage { state.withLock { $0 } }

    /// Changes the language now, and keeps it for the next launch.
    public static func use(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        state.withLock { $0 = language }
        // The same setting as Settings › CookFlow › Language, so iOS's own texts follow
        // from the next launch.
        let others = Locale.preferredLanguages.filter { AppLanguage(localization: $0) != language }
        defaults.set([language.rawValue] + others, forKey: "AppleLanguages")
    }

    public init(localization: String) {
        self = localization.hasPrefix("zh-Hant") ? .chineseTraditional : localization.hasPrefix("zh") ? .chineseSimplified : .english
    }

    public var isChinese: Bool { self != .english }

    /// The one to offer instead: English, or the Chinese this iPhone uses.
    public func other(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .english else { return .english }
        let chinese = preferred.first { $0.hasPrefix("zh") } ?? "zh-Hans"
        return ["zh-Hant", "zh-TW", "zh-HK", "zh-MO"].contains { chinese.hasPrefix($0) } ? .chineseTraditional : .chineseSimplified
    }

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
        if letters.contains(where: { (0x3400...0x9FFF).contains($0.value) }) { return .chineseSimplified }
        return letters.count >= 3 && letters.allSatisfy(\.isASCII) ? .english : nil
    }

    /// Simplified or Traditional characters, as the app is set. Other text is unchanged.
    public func inOwnCharacters(_ text: String) -> String {
        switch self {
        case .english: text
        case .chineseSimplified: text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text
        case .chineseTraditional: text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
        }
    }
}

extension String {
    /// A text in the app's language. Takes the place of Foundation's version of the same
    /// call, which only knows the language the app was opened in.
    public init(localized key: String.LocalizationValue) {
        self.init(localized: key, table: nil, bundle: AppLanguage.current.bundle, locale: AppLanguage.current.locale, comment: nil)
    }
}
