import AVFoundation
import CookFlowCore

/// The voice that reads steps aloud: the cook's pick, or the most natural one installed.
struct KitchenVoice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    /// "en-GB"
    let localeCode: String
    /// 1 basic, 2 enhanced, 3 premium.
    let quality: Int

    var qualityLabel: String? {
        switch quality {
        case 3: String(localized: "Premium")
        case 2: String(localized: "Enhanced")
        default: nil
        }
    }

    /// "United States · Premium"
    var detail: String {
        let region = Locale(identifier: localeCode).region.flatMap { AppLanguage.current.locale.localizedString(forRegionCode: $0.identifier) }
        return [region, qualityLabel].compactMap { $0 }.joined(separator: " · ")
    }

    static let defaultsKey = "cookflow.voice."

    static func pickedID(for language: VoiceLanguage, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: defaultsKey + language.rawValue)
    }

    static func pick(_ voice: KitchenVoice, for language: VoiceLanguage, defaults: UserDefaults = .standard) {
        defaults.set(voice.id, forKey: defaultsKey + language.rawValue)
    }

    /// The pick if it is still installed, else the first of the best-first list.
    static func chosen(from voices: [KitchenVoice], pickedID: String?) -> KitchenVoice? {
        voices.first { $0.id == pickedID } ?? voices.first
    }

    /// Best first: more natural voices, then the cook's own accent, then by name.
    static func sorted(_ voices: [KitchenVoice], localeCode: String) -> [KitchenVoice] {
        voices.sorted {
            if $0.quality != $1.quality { return $0.quality > $1.quality }
            if ($0.localeCode == localeCode) != ($1.localeCode == localeCode) { return $0.localeCode == localeCode }
            return $0.name < $1.name
        }
    }

    /// Installed voices for a language, without the joke and robot ones.
    static func installed(for language: VoiceLanguage) -> [KitchenVoice] {
        let code = language.localeCode()
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            // Simplified and Traditional Chinese are both read by the Mandarin voices.
            voice.language.hasPrefix(language.spokenCode + "-") && !voice.voiceTraits.contains(.isNoveltyVoice)
                && !voice.voiceTraits.contains(.isPersonalVoice) && !voice.identifier.contains("eloquence")
                && !voice.identifier.contains("speech.synthesis.voice")
        }
        return sorted(voices.map { KitchenVoice(id: $0.identifier, name: $0.name, localeCode: $0.language, quality: $0.quality.rawValue) }, localeCode: code)
    }

    static func voice(for language: VoiceLanguage) -> AVSpeechSynthesisVoice? {
        chosen(from: installed(for: language), pickedID: pickedID(for: language)).flatMap { AVSpeechSynthesisVoice(identifier: $0.id) }
            ?? AVSpeechSynthesisVoice(language: language.localeCode())
    }
}
