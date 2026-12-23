import Foundation
import NaturalLanguage

/// A language CookFlow can listen, speak and write recipes in on the device.
enum VoiceLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case vietnamese = "vi"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case italian = "it"
    case portuguese = "pt"

    /// The language the app is shown in: the iPhone's, or the one chosen for CookFlow in Settings.
    static let current = VoiceLanguage(localization: Bundle.main.preferredLocalizations.first ?? "en")

    init(localization: String) {
        self = Self.allCases.first { localization == $0.rawValue || localization.hasPrefix($0.rawValue + "-") } ?? .english
    }

    /// Accents to use, best first. The cook's region picks one when it is in the list.
    private var regions: [String] {
        switch self {
        case .english: ["US", "GB", "CA", "AU", "IN", "IE", "NZ", "SG", "ZA"]
        case .chineseSimplified: ["CN"]
        case .chineseTraditional: ["TW"]
        case .japanese: ["JP"]
        case .korean: ["KR"]
        case .vietnamese: ["VN"]
        case .spanish: ["MX", "ES", "US", "CL"]
        case .french: ["FR", "CA", "BE", "CH"]
        case .german: ["DE", "AT", "CH"]
        case .italian: ["IT", "CH"]
        case .portuguese: ["BR", "PT"]
        }
    }

    /// "zh" for both ways of writing Chinese.
    var spokenCode: String { String(rawValue.prefix(2)) }

    /// "es-MX", "zh-CN": the accent for the cook's region.
    func localeCode(region: String? = Locale.current.region?.identifier) -> String {
        let region = region.flatMap { regions.contains($0) ? $0 : nil } ?? regions[0]
        return "\(spokenCode)-\(region)"
    }

    var endsSentencesWithFullWidthStop: Bool { [.chineseSimplified, .chineseTraditional, .japanese].contains(self) }

    /// The language to read a sentence in. Recipes keep the language they were written
    /// in, so an English step in a Chinese app needs an English voice. Short Latin text,
    /// such as a dish name, is too little to judge and stays in the app's language.
    static func ofSentence(_ sentence: String, app: VoiceLanguage) -> VoiceLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = allCases.map { NLLanguage($0.rawValue) }
        recognizer.processString(sentence)
        guard let (found, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              let language = VoiceLanguage(rawValue: found.rawValue), language.spokenCode != app.spokenCode else { return app }
        let isLatin = !["zh", "ja", "ko"].contains(language.spokenCode)
        return confidence > 0.8 && (!isLatin || sentence.count >= 20) ? language : app
    }

    /// Splits text to read into sentences, each with its language.
    static func sentences(in text: String, app: VoiceLanguage) -> [(text: String, language: VoiceLanguage)] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).compactMap { range in
            let sentence = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            return sentence.isEmpty ? nil : (sentence, ofSentence(sentence, app: app))
        }
    }
}
