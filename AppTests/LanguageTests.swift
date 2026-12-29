import Foundation
import Testing
@testable import CookFlow

@Suite("Voice commands in every language")
struct VoiceVocabularyTests {
    @Test("phrases become commands", arguments: [
        (VoiceLanguage.chineseSimplified, "好了", CookingCommand.done), (.chineseSimplified, "嗯，我做好了。", .done), (.chineseSimplified, "下一步是什么？", .whatsNext),
        (.chineseSimplified, "再加五分钟", .addMinutes(5)), (.chineseSimplified, "加10分钟", .addMinutes(10)), (.chineseSimplified, "还有多久", .timeLeft),
        (.chineseTraditional, "我做好了", .done), (.chineseTraditional, "接下來呢", .whatsNext), (.chineseTraditional, "加兩分鐘", .addMinutes(2)),
        (.japanese, "はい、できました。", .done), (.japanese, "次は何ですか", .whatsNext), (.japanese, "5分追加して", .addMinutes(5)), (.japanese, "もう一度お願いします", .repeatStep),
        (.korean, "다 했어요", .done), (.korean, "다음은 뭐야?", .whatsNext), (.korean, "5분 추가해 줘", .addMinutes(5)), (.korean, "잠깐만", .pause),
        (.vietnamese, "Xong rồi", .done), (.vietnamese, "tiếp theo là gì", .whatsNext), (.vietnamese, "thêm năm phút", .addMinutes(5)),
        (.spanish, "¡Ya terminé!", .done), (.spanish, "¿Qué sigue?", .whatsNext), (.spanish, "Añade cinco minutos por favor", .addMinutes(5)), (.spanish, "cuanto falta", .timeLeft),
        (.french, "J’ai fini.", .done), (.french, "Étape suivante", .whatsNext), (.french, "ajoute 5 minutes", .addMinutes(5)), (.french, "Répète", .repeatStep),
        (.german, "Ich bin fertig", .done), (.german, "Was kommt als Nächstes?", .whatsNext), (.german, "noch fünf Minuten", .addMinutes(5)), (.german, "Weiter", .resume),
        (.italian, "Ho finito", .done), (.italian, "Cosa viene dopo?", .whatsNext), (.italian, "aggiungi cinque minuti", .addMinutes(5)), (.italian, "quanto manca", .timeLeft),
        (.portuguese, "Terminei!", .done), (.portuguese, "próximo passo", .whatsNext), (.portuguese, "mais cinco minutos", .addMinutes(5)), (.portuguese, "quanto falta", .timeLeft),
        (.english, "Why?", .why), (.chineseSimplified, "为什么要这样？", .why), (.japanese, "どうしてですか", .why), (.korean, "왜요?", .why), (.vietnamese, "tại sao vậy", .why),
        (.spanish, "¿Por qué?", .why), (.french, "Pourquoi ?", .why), (.german, "Wieso das?", .why), (.italian, "Perché?", .why), (.portuguese, "Por quê?", .why),
    ])
    func understood(language: VoiceLanguage, heard: String, command: CookingCommand) {
        #expect(CookingCommand.parse(heard, language: language) == command)
    }

    @Test("kitchen talk does nothing", arguments: [
        (VoiceLanguage.chineseSimplified, "你做好作业了吗"), (.chineseSimplified, "加点盐"), (.chineseSimplified, "好吃"), (.chineseTraditional, "加一點鹽"),
        (.japanese, "塩を足して"), (.japanese, "宿題は終わったの"), (.korean, "숙제 다 했어"), (.korean, "소금 추가해"), (.vietnamese, "con làm xong bài tập chưa"),
        (.spanish, "añade sal"), (.spanish, "¿ya terminaste la tarea?"), (.french, "ajoute du sel"), (.french, "tu as fini tes devoirs"),
        (.german, "bist du fertig mit den Hausaufgaben"), (.german, "noch etwas Salz"), (.italian, "aggiungi il sale"), (.portuguese, "coloca mais sal"),
    ])
    func ignored(language: VoiceLanguage, heard: String) {
        #expect(CookingCommand.parse(heard, language: language) == nil)
    }

    @Test("every language knows every command, and understands the hints it gives the recogniser", arguments: VoiceLanguage.allCases)
    func complete(language: VoiceLanguage) {
        let commands = VoiceVocabulary.of(language).examples.map { CookingCommand.parse($0, language: language) }
        #expect(commands == [.done, .whatsNext, .repeatStep, .why, .timeLeft, .pause, .resume, .stopListening, .addMinutes(5)])
    }
}

@Suite("Languages")
struct VoiceLanguageTests {
    @Test("the app's language, from the names iOS uses", arguments: [
        ("en", VoiceLanguage.english), ("zh-Hans", .chineseSimplified), ("zh-Hant-HK", .chineseTraditional), ("pt-BR", .portuguese), ("fr-CA", .french), ("sv", .english),
    ])
    func named(localization: String, language: VoiceLanguage) {
        #expect(VoiceLanguage(localization: localization) == language)
    }

    @Test("the accent follows the cook's region when there is one")
    func accents() {
        #expect(VoiceLanguage.spanish.localeCode(region: "ES") == "es-ES")
        #expect(VoiceLanguage.spanish.localeCode(region: "AR") == "es-MX")
        #expect(VoiceLanguage.french.localeCode(region: "CA") == "fr-CA")
        #expect(VoiceLanguage.chineseTraditional.localeCode(region: "US") == "zh-TW")
    }

    @Test("a recipe in another language is read in that language; a short dish name is not")
    func mixed() {
        #expect(VoiceLanguage.ofSentence("Sear the pork belly until golden on every side.", app: .chineseSimplified) == .english)
        #expect(VoiceLanguage.ofSentence("把五花肉煎到两面金黄。", app: .english).spokenCode == "zh")
        #expect(VoiceLanguage.ofSentence("Pad thai", app: .german) == .german)
        #expect(VoiceLanguage.ofSentence("把五花肉煎到兩面金黃。", app: .chineseSimplified) == .chineseSimplified)
    }

    @Test("text to read is split into sentences")
    func sentences() {
        #expect(VoiceLanguage.sentences(in: "Nice! Next up: rice. Rinse it well.", app: .english).map(\.text) == ["Nice!", "Next up: rice.", "Rinse it well."])
    }
}

@Suite("Voices")
struct KitchenVoiceTests {
    private func voice(_ name: String, _ code: String, _ quality: Int) -> KitchenVoice { KitchenVoice(id: name, name: name, localeCode: code, quality: quality) }

    @Test("the most natural voice comes first, then the cook's accent; a pick wins while it is installed")
    func order() {
        let voices = KitchenVoice.sorted([voice("Samantha", "en-US", 1), voice("Daniel", "en-GB", 1), voice("Zoe", "en-US", 2), voice("Ava", "en-GB", 3)], localeCode: "en-GB")
        #expect(voices.map(\.name) == ["Ava", "Zoe", "Daniel", "Samantha"])
        #expect(KitchenVoice.chosen(from: voices, pickedID: "Zoe")?.name == "Zoe")
        #expect(KitchenVoice.chosen(from: voices, pickedID: "Deleted")?.name == "Ava")
        #expect(KitchenVoice.chosen(from: [], pickedID: nil) == nil)
    }

    @Test("a pick is remembered for each language")
    func remembered() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        KitchenVoice.pick(voice("Zoe", "en-US", 2), for: .english, defaults: defaults)
        #expect(KitchenVoice.pickedID(for: .english, defaults: defaults) == "Zoe")
        #expect(KitchenVoice.pickedID(for: .french, defaults: defaults) == nil)
    }
}

/// Reads the translations inside the built app.
@Suite("Translations")
struct TranslationTests {
    static let translated = [VoiceLanguage.chineseSimplified]

    private func texts(_ table: String, _ language: VoiceLanguage) throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: table, withExtension: "strings", subdirectory: nil, localization: language.rawValue))
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    /// "%2$@ %1$lld" and "%lld %@" both become ["1lld", "2@"].
    private func placeholders(_ text: String) -> [String] {
        var count = 0
        return text.matches(of: /%(?:(\d)\$)?(lld|@)/).map { match in
            count += 1
            return "\(match.1.map(String.init) ?? "\(count)")\(match.2)"
        }.sorted()
    }

    @Test("the app comes in English and mainland Chinese, nothing else")
    func shipped() { #expect(Set(Bundle.main.localizations).subtracting(["Base"]) == ["en", "zh-Hans"]) }

    @Test("every text is translated, with the same values filled in", arguments: translated)
    func complete(language: VoiceLanguage) throws {
        let all = try texts("Localizable", language)
        #expect(all.count > 300)
        for (english, translation) in all { #expect(placeholders(english) == placeholders(translation), "\(english)") }
    }

    @Test("Siri and the permission questions speak the language too", arguments: translated)
    func siriAndPermissions(language: VoiceLanguage) throws {
        let phrases = try texts("AppShortcuts", language)
        #expect(phrases.count >= 10)
        #expect(phrases.values.allSatisfy { $0.contains("${applicationName}") })
        let info = try texts("InfoPlist", language)
        #expect(info.keys.contains("NSMicrophoneUsageDescription"))
        // Without it, Apple's shortcuts button leaves the app's name out in this language.
        #expect(info["CFBundleDisplayName"] == "CookFlow")
    }

    @Test("the commands the screen suggests are ones it understands", arguments: translated)
    func suggestions(language: VoiceLanguage) throws {
        let all = try texts("Localizable", language)
        let quoted = { (key: String) in (all[key] ?? "").matches(of: /[“„「«]\s?(.+?)\s?[”“」»]/).map { CookingCommand.parse(String($0.1), language: language) } }
        #expect(quoted("Say “I’m done”, “what’s next” or “add 5 minutes”") == [.done, .whatsNext, .addMinutes(5)])
        #expect(quoted("Time's up on this one. Tell me “I'm done” when you're ready.") == [.done])
        #expect(quoted("Reads steps aloud and listens for “I'm done”") == [.done])
    }
}
