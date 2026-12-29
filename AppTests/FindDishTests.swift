import CookFlowCore
import Foundation
import RecipeAI
import SwiftData
import Testing
@testable import CookFlow

@Suite("Dish names")
struct DishNameTests {
    @Test("the dish in a sentence", arguments: [
        ("I want to cook chicken fried rice", "chicken fried rice"), ("Let's make some mapo tofu tonight", "mapo tofu"), ("Okay, I'd like to have pad thai please", "pad thai"),
        ("How do I make carbonara?", "carbonara"), ("chicken fried rice", "chicken fried rice"),
        ("我想做鸡肉炒饭", "鸡肉炒饭"), ("今晚想吃红烧肉", "红烧肉"), ("麻婆豆腐怎么做？", "麻婆豆腐"), ("我想煮雞肉炒飯", "雞肉炒飯"),
        ("牛丼を作りたいです", "牛丼"), ("カルボナーラの作り方", "カルボナーラ"), ("불고기를 만들고 싶어요", "불고기"),
        ("Tôi muốn nấu thịt kho trứng", "thịt kho trứng"), ("Quiero cocinar pollo asado", "pollo asado"), ("Je veux faire une ratatouille", "ratatouille"),
        ("Ich möchte heute Schnitzel kochen", "Schnitzel"), ("Vorrei fare la carbonara", "carbonara"), ("Quero fazer frango assado", "frango assado"),
    ])
    func sentence(said: String, dish: String) {
        #expect(DishName.dish(in: said) == dish)
    }

    @Test("names are compared without accents, case or Chinese script; unlike dishes don't match")
    func likeness() {
        #expect(DishName.likeness("PHO BO", "Phở bò") == 1)
        #expect(DishName.likeness("雞肉炒飯", "鸡肉炒饭") == 1)
        #expect(DishName.likeness("fried rice", "Chicken fried rice") >= 0.85)
        #expect(DishName.likeness("egg fried rice", "Chicken fried rice") > 0.35)
        #expect(DishName.likeness("mapo tofu", "Chicken fried rice") == 0)
        #expect(DishName.likeness("rice", "Licorice cake") == 0)
        #expect(DishName.likeness("", "Rice") == 0)
    }
}

@Suite("One dish or several")
struct DishSplitterTests {
    @Test("dishes in a sentence", arguments: [
        ("我想吃葱爆牛肉和胡萝卜炒肉", ["葱爆牛肉", "胡萝卜炒肉"]), ("我想吃葱爆牛肉", ["葱爆牛肉"]), ("今晚想做红烧肉、麻婆豆腐还有蛋炒饭", ["红烧肉", "麻婆豆腐", "蛋炒饭"]),
        ("番茄和鸡蛋炒饭", ["番茄和鸡蛋炒饭"]), ("土豆和牛肉", ["土豆和牛肉"]), ("我想煮蔥爆牛肉跟番茄炒蛋", ["蔥爆牛肉", "番茄炒蛋"]), ("青椒肉丝，紫菜蛋花汤", ["青椒肉丝", "紫菜蛋花汤"]),
        ("I want to cook beef stew and garlic bread", ["beef stew", "garlic bread"]), ("mac and cheese", ["mac and cheese"]), ("Let's make chicken fried rice, mapo tofu and miso soup", ["chicken fried rice", "mapo tofu", "miso soup"]),
        ("salt and pepper shrimp", ["salt and pepper shrimp"]), ("beef and broccoli", ["beef and broccoli"]), ("red beans and rice", ["red beans and rice"]), ("pasta with tomatoes and basil", ["pasta with tomatoes and basil"]),
        ("I want to cook beef stew and garlic shrimp", ["beef stew", "garlic shrimp"]), ("pasta with tomatoes and garlic butter", ["pasta with tomatoes and garlic butter"]),
        ("beef stew and beef stew", ["beef stew"]), ("  ", []),
    ])
    func split(sentence: String, dishes: [String]) {
        #expect(DishSplitter().dishes(in: sentence) == dishes)
    }
}

@Suite("App language")
struct AppLanguageTests {
    @Test("the language something was typed in", arguments: [
        ("葱爆牛肉", AppLanguage.chineseSimplified), ("beef stew", .english), ("我想做 pizza", .chineseSimplified),
    ])
    func typed(text: String, language: AppLanguage) { #expect(AppLanguage.typed(text) == language) }

    @Test("other languages aren't mistaken for either", arguments: ["カレーライス", "불고기", "phở bò", "12", ""])
    func neither(text: String) { #expect(AppLanguage.typed(text) == nil) }

    @Test("Chinese is offered in the characters this iPhone uses, English otherwise")
    func other() {
        #expect(AppLanguage.english.other(preferred: ["en-US"]) == .chineseSimplified)
        #expect(AppLanguage.english.other(preferred: ["en-US", "zh-Hant-TW"]) == .chineseTraditional)
        #expect(AppLanguage.chineseTraditional.other(preferred: ["zh-Hant-TW"]) == .english)
        #expect(AppLanguage(localization: "de") == .english)
    }

    @Test("texts and dates can be read in either language")
    func texts() {
        #expect(String(localized: "Cook", table: nil, bundle: AppLanguage.chineseSimplified.bundle, locale: AppLanguage.chineseSimplified.locale, comment: nil) != "Cook")
        #expect(AppLanguage.english.inOwnCharacters("酱油") == "酱油")
        #expect(AppLanguage.chineseTraditional.inOwnCharacters("酱油") == "醬油")
    }
}

@Suite("Starter recipes")
struct StarterLibraryTests {
    private let library = StarterLibrary.shared
    private let vocabulary = IngredientVocabulary.shared

    @Test("every dish is complete in every language", arguments: VoiceLanguage.allCases)
    func complete(language: VoiceLanguage) {
        #expect(library.dishes.count == 20)
        for dish in library.dishes {
            #expect(!(dish.names[language] ?? "").isEmpty)
            #expect(dish.texts[language]?.count == dish.steps.count, "\(dish.id)")
            let draft = dish.draft(language)
            #expect(draft.ingredients.count == dish.lines.count, "\(dish.id)")
            #expect(draft.steps.allSatisfy { !$0.text.isEmpty && $0.durationMin >= $0.activeMin }, "\(dish.id)")
            #expect(draft.steps.allSatisfy { $0.isAhead == !$0.quickText.isEmpty }, "\(dish.id)")
            #expect(draft.totalMinutes != nil, "\(dish.id) can't be planned")
        }
    }

    @Test("ingredients and swaps have all their names, and swaps only use known ingredients")
    func vocabularyIsComplete() {
        #expect(vocabulary.entries.count > 90)
        #expect(vocabulary.entries.values.allSatisfy { entry in entry.names.count == 11 && entry.names.values.allSatisfy { !$0.isEmpty } })
        #expect(SwapTable.shared.ids.subtracting(vocabulary.entries.keys).isEmpty)
        #expect(SwapTable.shared.ids.count > 60)
    }

    @Test("the crying tiger is dried overnight, or 45 minutes in the quick version")
    func cryingTiger() throws {
        let draft = try #require(library.dishes.first { $0.id == "crying_tiger" }).draft(.english)
        let first = try #require(draft.steps.first)
        #expect(first.isAhead && first.durationMin == 720 && first.quickMinutes == 45)
        #expect(first.text.contains("paper towel") && first.text.contains("overnight"))
        #expect(try #require(draft.totalMinutes) < 90)
    }
}

/// Says its phrases at once, then waits to be stopped, like a quiet microphone.
@MainActor
private final class SayingListener: VoiceListening {
    private let phrases: [HeardPhrase]
    private var continuation: AsyncStream<HeardPhrase>.Continuation?

    init(phrases: [HeardPhrase]) { self.phrases = phrases }

    func start() async throws(VoiceProblem) -> AsyncStream<HeardPhrase> {
        let (stream, continuation) = AsyncStream.makeStream(of: HeardPhrase.self)
        self.continuation = continuation
        phrases.forEach { continuation.yield($0) }
        return stream
    }

    func setMuted(_ muted: Bool) {}
    func stop() { continuation?.finish() }
}

@MainActor
@Suite("Finding a dish")
struct DishSearchTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
    }

    private func recipe(_ title: String) -> Recipe {
        let recipe = Recipe(title: title)
        context.insert(recipe)
        return recipe
    }

    @Test("a dish is found by its name in any language, the cook's own first", arguments: ["chicken fried rice", "鸡肉炒饭", "雞肉炒飯", "鶏肉チャーハン", "Cơm chiên gà", "arroz frito con pollo"])
    func anyLanguage(query: String) {
        let mine = recipe("Chicken fried rice"), other = recipe("Mapo tofu")
        let found = DishSearch.results(for: query, recipes: [other, mine])
        #expect(found.yours.first === mine)
        #expect(!found.yours.contains { $0 === other })
        // Already the cook's own, so not offered twice.
        #expect(!found.starters.contains { $0.id == "chicken_fried_rice" })
        #expect(DishSearch.results(for: query, recipes: []).starters.first?.id == "chicken_fried_rice")
    }

    @Test("a dish nobody has finds nothing")
    func nothing() {
        #expect(DishSearch.results(for: "beef wellington", recipes: [recipe("Mapo tofu")]).isEmpty)
        #expect(DishSearch.results(for: "  ", recipes: [recipe("Mapo tofu")]).isEmpty)
    }

    @Test("the web is searched in the app's language")
    func web() {
        func words(_ dish: String, _ app: AppLanguage) -> [String?] { WebRecipeSearch.searches(for: dish, app: app).map { $0.query()?.removingPercentEncoding } }
        #expect(words("crying tiger", .english) == ["q=crying tiger recipe", "q=how to make crying tiger"])
        #expect(words("葱爆牛肉", .chineseSimplified).first == "q=蔥爆牛肉 食譜")
        #expect(words("胡萝卜炒肉", .chineseSimplified).first == "q=紅蘿蔔炒肉 食譜")
    }

    @Test("a page is used when it has a whole recipe for the dish in the app's language, in its characters")
    func usable() throws {
        let page = SourceRecipe(title: "【食譜】蔥爆牛肉", servings: 2, ingredients: ["牛肉 300克", "蔥 3根", "醬油 1大匙"], steps: ["牛肉切絲，醃十分鐘。", "大火爆香蔥段，下牛肉翻炒。"], url: URL(string: "https://example.com/1"), siteName: "example.com")
        let found = try #require(WebRecipeSearch.usable(page, for: "葱爆牛肉", app: .chineseSimplified))
        #expect(found.title == "葱爆牛肉" && found.ingredients[2] == "酱油 1大匙" && found.steps[1].hasPrefix("大火爆香葱段"))
        #expect(WebRecipeSearch.usable(page, for: "葱爆牛肉", app: .english) == nil)
        #expect(WebRecipeSearch.usable(page, for: "麻婆豆腐", app: .chineseSimplified) == nil)
        var short = page
        short.steps = ["炒熟。"]
        #expect(WebRecipeSearch.usable(short, for: "葱爆牛肉", app: .chineseSimplified) == nil)
    }

    @Test("a site's list of recipes leads to the ones for the dish")
    func lists() throws {
        let html = #"<a href="/users/1">Ann</a><a class="x" aria-label="前往 蘋果炒肉絲食譜" href="/recipes/1"></a><a href="/recipes/2"><h2>紅蘿蔔炒肉絲</h2></a><a href="https://other.example/3">紅蘿蔔炒肉絲</a>"#
        let links = RecipePageReader.links(html: html, url: try #require(URL(string: "https://example.com/search/x/")))
        #expect(links.map(\.url.absoluteString) == ["https://example.com/users/1", "https://example.com/recipes/1", "https://example.com/recipes/2"])
        #expect(links.filter { DishName.isTitle($0.title, for: "胡萝卜炒肉") }.map(\.url.path) == ["/recipes/2"])
    }

    @Test("a page is for the dish only when its title names all of it", arguments: [
        ("胡萝卜炒肉", "紅蘿蔔炒肉絲【家常菜】", true), ("胡萝卜炒肉", "胡萝卜炒蛋", false), ("番茄炒蛋", "超簡單！蕃茄炒雞蛋", true), ("葱爆牛肉", "蔥爆羊肉", false),
        ("beef stew", "Best Ever Beef Stew Recipe", true), ("beef stew", "Chicken Stew", false), ("beef tacos", "Easy Ground Beef Taco Recipe", true),
    ])
    func titles(dish: String, title: String, fits: Bool) { #expect(DishName.isTitle(title, for: dish) == fits) }

    @Test("every dish asked for gets a recipe: the app's, the web's, or one written by the AI")
    func hunt() async throws {
        let page = SourceRecipe(title: "Beef stew", servings: 2, ingredients: ["500 g beef", "2 carrots", "1 onion"], steps: ["Brown the beef for 10 minutes.", "Simmer for 1 hour."], url: URL(string: "https://example.com/stew"), siteName: "example.com")
        let hunt = DishHunt(generator: MockRecipeGenerator(), web: FixedRecipeSearch(recipes: ["beef stew": page]))
        await hunt.run(DishRequest(words: "chicken fried rice, beef stew, moon soup"), recipes: [])
        #expect(hunt.isDone && !hunt.hasFailures)
        #expect(hunt.results.map(\.query) == ["chicken fried rice", "beef stew", "moon soup"])
        #expect(hunt.results[0].starterID == "chicken_fried_rice")
        #expect(hunt.results[1].draft.sourceURL == "https://example.com/stew")
        #expect(hunt.results[2].draft.isAIDraft)

        // "Find another" leaves out what was turned down.
        await hunt.run(DishRequest(words: "beef stew", dishes: ["beef stew"], seen: ["https://example.com/stew"]), recipes: [])
        #expect(hunt.results.first?.draft.isAIDraft == true)
    }

    @Test("one dish that can't be found doesn't stop the others")
    func partly() async {
        let hunt = DishHunt(generator: MockRecipeGenerator(isAvailable: false), web: FixedRecipeSearch())
        await hunt.run(DishRequest(words: "chicken fried rice and moon soup"), recipes: [])
        #expect(hunt.isDone && hunt.hasFailures && hunt.results.count == 1)
    }

    @Test("a saved recipe is used only when it is surely the same dish")
    func known() {
        let mine = recipe("Beef stew")
        #expect(DishHunt.known("beef stew", recipes: [mine])?.recipeID == mine.id)
        #expect(DishHunt.known("beef", recipes: [mine]) == nil)
        #expect(DishHunt.known("beef stew", recipes: [mine], seen: [mine.id.uuidString]) == nil)
    }

    @Test("a recipe is saved and planned with its swaps, and found by what was searched")
    func addToTonight() throws {
        let dish = try #require(StarterLibrary.shared.dishes.first { $0.id == "crying_tiger" })
        let model = RecipeCheckModel(RecipeToCheck(draft: dish.draft(.english), query: "waterfall beef"), recipes: [])
        #expect(model.origin == .starter)
        let index = try #require(model.draft.ingredients.firstIndex { $0.name == "Tamarind paste" })
        let swap = try #require(SwapTable.shared.swaps(for: "Tamarind paste", quantity: 1, unit: "tbsp").first)
        model.choose(swap, always: false, at: index)
        #expect(try model.addToTonight(sessions: [], context: context) == .added)

        let saved = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
        let session = try #require(try context.fetch(FetchDescriptor<CookSession>()).first)
        #expect(saved.searchNames.contains("waterfall beef"))
        #expect(saved.orderedIngredients.contains { $0.name == "Tamarind paste" && $0.replacement.isEmpty })
        #expect(session.swaps(for: saved).count == 1)

        // Looking the same dish up again uses the saved recipe instead of a second copy.
        let again = RecipeCheckModel(RecipeToCheck(draft: dish.draft(.english)), recipes: [saved])
        #expect(again.existing === saved)
        #expect(try again.addToTonight(sessions: [session], context: context) == .alreadyAdded)
        #expect(try context.fetch(FetchDescriptor<Recipe>()).count == 1)
    }

    @Test("a full plan doesn't leave a recipe behind")
    func full() throws {
        let session = CookSession(targetServeAt: nil)
        context.insert(session)
        session.recipes = (0..<RecipeDetailViewModel.maxDishesTonight).map { recipe("Dish \($0)") }
        try context.save()
        let model = RecipeCheckModel(RecipeToCheck(draft: RecipeDraft(title: "One more")), recipes: [])
        #expect(try model.addToTonight(sessions: [session], context: context) == .full)
        #expect(try context.fetch(FetchDescriptor<Recipe>()).count == RecipeDetailViewModel.maxDishesTonight)
    }

    @Test("a page without a recipe fails with a reason, which can be cleared")
    func finder() async {
        let bad = DishFinder(generator: MockRecipeGenerator())
        #expect(await bad.read(html: "<p>A video</p>", url: URL(string: "https://example.com")!) == nil)  // test-only force unwrap
        guard case .failed(let message) = bad.phase else { Issue.record("expected failure"); return }
        #expect(message.contains("caption"))
        bad.clearFailure()
        #expect(bad.phase == .idle)
    }

    @Test("a said dish is used after a pause")
    func listening() async {
        let script = SayingListener(phrases: [HeardPhrase(text: "I want to cook", start: 0, end: 1, isFinal: true), HeardPhrase(text: "mapo tofu", start: 1, end: 2, isFinal: false)])
        let listener = DishListener(listener: script, silence: .milliseconds(20))
        var heard: String?
        await listener.start { heard = $0 }
        #expect(heard == "I want to cook mapo tofu")
        #expect(!listener.isListening)
    }
}

/// Uses the real web and the on-device model, so it only runs when asked:
/// TEST_RUNNER_LIVE_DISHES="我想吃葱爆牛肉和胡萝卜炒肉" TEST_RUNNER_LIVE_LANGUAGE=zh-Hans xcodebuild test …
@MainActor
@Suite("Live recipe search", .enabled(if: ProcessInfo.processInfo.environment["LIVE_DISHES"] != nil))
struct LiveDishTests {
    @Test("real recipes are found and prepared")
    func live() async throws {
        let environment = ProcessInfo.processInfo.environment
        let words = try #require(environment["LIVE_DISHES"])
        let before = AppLanguage.current
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        AppLanguage.use(AppLanguage(localization: environment["LIVE_LANGUAGE"] ?? "en"), defaults: defaults)
        defer { AppLanguage.use(before, defaults: defaults) }
        let hunt = DishHunt(generator: OnDeviceRecipeGenerator(), web: WebRecipeSearch())
        let start = ContinuousClock.now
        await hunt.run(DishRequest(words: words), recipes: [])
        print("LIVE \(hunt.rows.map { "\($0.dish): \($0.state)" }) in \(ContinuousClock.now - start)")
        for item in hunt.results {
            let draft = item.draft
            print("LIVE # \(draft.title) \(draft.emoji) serves \(draft.servings) \(draft.totalMinutes ?? 0) min, \(draft.sourceURL ?? "\(draft.source)")")
            print("LIVE   " + draft.ingredients.map { "\($0.name) \($0.quantity.formatted()) \($0.unit ?? "")" }.joined(separator: " | "))
            for step in draft.steps { print("LIVE   \(step.durationMin)/\(step.activeMin) \(step.text)") }
        }
        #expect(hunt.isDone && !hunt.hasFailures)
    }
}
