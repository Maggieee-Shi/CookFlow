import CookFlowCore
import Foundation
import Observation
import RecipeAI

/// What to find: one dish or several, and what was already seen and not wanted.
struct DishRequest: Hashable {
    /// What the cook typed or said, without "I want to cook".
    var words: String
    var dishes: [String]
    /// Pages, saved recipes and starter recipes the cook has turned down.
    var seen: Set<String> = []
    /// Other dishes of the same request, waiting to be checked.
    var waiting: [RecipeToCheck] = []

    init(words: String, dishes: [String]? = nil, seen: Set<String> = [], waiting: [RecipeToCheck] = []) {
        // One spelling for the title, the search and the AI.
        let words = AppLanguage.current.inOwnCharacters(words)
        self.words = words
        self.dishes = dishes ?? DishSplitter().dishes(in: words)
        self.seen = seen
        self.waiting = waiting
    }
}

/// Gets a recipe for every dish asked for, without asking the cook where to look: a saved
/// recipe, one of the app's, or else the AI prepares one from the web. Only when the web
/// has none does the AI write one itself, and that one is labelled.
@MainActor
@Observable
final class DishHunt {
    enum State: Equatable {
        case searching
        case reading(String)
        case writing
        case found
        case failed(String)
    }

    struct Row: Identifiable, Equatable {
        let id: Int
        let dish: String
        var emoji = "🍽️"
        var state = State.searching
    }

    private(set) var rows: [Row] = []
    private(set) var found: [Int: RecipeToCheck] = [:]
    private let generator: any RecipeGenerating
    private let web: any RecipeSearching
    private var seen: Set<String> = []

    init(generator: any RecipeGenerating, web: (any RecipeSearching)? = nil) {
        self.generator = generator
        self.web = web ?? (UITestMode.isOn ? FixedRecipeSearch() : WebRecipeSearch())
    }

    var isDone: Bool { !rows.isEmpty && rows.allSatisfy { if case .failed = $0.state { true } else { $0.state == .found } } }
    var hasFailures: Bool { rows.contains { if case .failed = $0.state { true } else { false } } }
    /// In the order they were asked for.
    var results: [RecipeToCheck] { found.sorted { $0.key < $1.key }.map(\.value) }

    func run(_ request: DishRequest, recipes: [Recipe]) async {
        rows = request.dishes.enumerated().map { Row(id: $0, dish: $1) }
        found = [:]
        seen = request.seen
        // Sites answer slowly and don't mind company; the AI does one thing at a time.
        var searches: [Int: Task<SourceRecipe?, Never>] = [:]
        for (index, dish) in request.dishes.enumerated() {
            if let known = Self.known(dish, recipes: recipes, seen: request.seen) {
                finish(index, RecipeToCheck(draft: known.draft, recipeID: known.recipeID, query: dish, starterID: known.starterID, seen: seen))
            } else {
                searches[index] = Task { [web] in
                    await web.recipe(for: dish, skipping: request.seen) { site in
                        if self.rows.indices.contains(index), self.rows[index].state != .found { self.rows[index].state = .reading(site) }
                    }
                }
            }
        }
        for (index, search) in searches.sorted(by: { $0.key < $1.key }) {
            let source = await withTaskCancellationHandler { await search.value } onCancel: { search.cancel() }
            guard !Task.isCancelled else { searches.values.forEach { $0.cancel() }; return }
            await prepare(index, dish: request.dishes[index], source: source)
            guard !Task.isCancelled else { searches.values.forEach { $0.cancel() }; return }
        }
    }

    private func prepare(_ index: Int, dish: String, source: SourceRecipe?) async {
        rows[index].state = .writing
        do {
            let draft = if let source { try await generator.recipe(from: source) } else { try await generator.recipe(fromText: dish) }
            guard !Task.isCancelled else { return }
            finish(index, RecipeToCheck(draft: draft.fillingIn(), query: dish, seen: seen))
        } catch {
            guard !Task.isCancelled else { return }
            rows[index].state = .failed(error as? RecipeAIError == .unavailable
                ? String(localized: "No recipe found. Check the name and your internet connection.") : CaptureViewModel.message(for: error))
        }
    }

    private func finish(_ index: Int, _ item: RecipeToCheck) {
        found[index] = item
        if !item.draft.emoji.isEmpty { rows[index].emoji = item.draft.emoji }
        rows[index].state = .found
    }

    /// A recipe the phone already has that is surely this dish, in the app's language.
    static func known(_ dish: String, recipes: [Recipe], seen: Set<String> = []) -> RecipeToCheck? {
        let app = AppLanguage.current
        let results = DishSearch.results(for: dish, recipes: recipes.filter { !seen.contains($0.id.uuidString) })
        let mine = results.yours.first { recipe in
            let names = [recipe.title] + recipe.searchNames
            let sure = names.contains { DishSearch.isSame(dish, $0) } || StarterLibrary.shared.dishes.contains { starter in
                starter.names.values.contains { DishSearch.isSame(dish, $0) } && starter.names.values.contains { DishSearch.isSame(recipe.title, $0) }
            }
            return sure && (AppLanguage.typed(recipe.orderedSteps.map(\.text).joined())?.isChinese ?? app.isChinese) == app.isChinese
        }
        if let mine { return RecipeToCheck(draft: RecipeDraft(recipe: mine), recipeID: mine.id, query: dish) }
        let starter = results.starters.first { starter in !seen.contains(starter.id) && starter.names.values.contains { DishSearch.isSame(dish, $0) } }
        return starter.map { RecipeToCheck(draft: $0.draft(.current), query: dish, starterID: $0.id) }
    }
}
