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

    @Test("the web search uses the dish's language, and a site that opens in the cook's region")
    func web() throws {
        let english = try #require(DishSearch.webSearch(for: "crying tiger", region: "US", app: .english))
        #expect(english.host() == "duckduckgo.com" && english.query()?.contains("recipe") == true)
        let chinese = try #require(DishSearch.webSearch(for: "鸡肉炒饭", region: "CN", app: .chineseSimplified))
        #expect(chinese.host() == "cn.bing.com" && chinese.query()?.removingPercentEncoding?.contains("做法") == true)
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

    @Test("writing with AI gives a draft, and a failure can be cleared")
    func finder() async {
        let good = DishFinder(generator: MockRecipeGenerator())
        #expect(await good.write("mapo tofu") != nil)
        #expect(good.phase == .idle)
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
