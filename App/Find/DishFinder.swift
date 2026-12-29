import CookFlowCore
import Foundation
import Observation
import RecipeAI
import Scheduler
import SwiftData

/// What a search for a dish found: the cook's own recipes first, then the app's.
struct DishResults {
    var yours: [Recipe] = []
    var starters: [StarterDish] = []
    var isEmpty: Bool { yours.isEmpty && starters.isEmpty }
}

@MainActor
enum DishSearch {
    /// Below this a name has nothing to do with the search.
    private static let close = 0.35
    /// Sure enough to treat two names as the same dish.
    private static let same = 0.85

    /// Finds a dish by its name in any of the app's languages: "鸡肉炒饭" finds a recipe
    /// saved as "Chicken fried rice", because the starter recipes know both names.
    static func results(for query: String, recipes: [Recipe], starters: [StarterDish] = StarterLibrary.shared.dishes) -> DishResults {
        guard !DishName.key(query).isEmpty else { return DishResults() }
        let ranked = starters.map { dish in (dish, dish.names.values.map { DishName.likeness(query, $0) }.max() ?? 0) }
        let otherNames = ranked.filter { $0.1 >= same }.flatMap { $0.0.names.values }
        let yours = recipes.map { recipe -> (Recipe, Double) in
            let names = [recipe.title] + recipe.searchNames
            let direct = names.map { DishName.likeness(query, $0) }.max() ?? 0
            let translated = otherNames.contains { DishName.likeness($0, recipe.title) >= same } ? same : 0
            return (recipe, max(direct, translated))
        }
        let saved = Set(recipes.flatMap { [$0.title] + $0.searchNames }.map(DishName.key))
        return DishResults(
            yours: yours.filter { $0.1 >= close }.sorted { $0.1 > $1.1 }.map(\.0),
            starters: ranked.filter { $0.1 >= close && !$0.0.names.values.contains { saved.contains(DishName.key($0)) } }.sorted { $0.1 > $1.1 }.map(\.0)
        )
    }

    /// A web search in the language of the dish's name.
    static func webSearch(for dish: String, region: String? = Locale.current.region?.identifier, app: VoiceLanguage = .current) -> URL? {
        let language = DishName.isCompact(dish) ? VoiceLanguage.ofSentence(dish, app: app) : app
        let word = switch language {
        case .chineseSimplified: "做法"
        case .chineseTraditional: "食譜"
        case .japanese: "レシピ"
        case .korean: "레시피"
        case .vietnamese: "cách làm"
        case .spanish: "receta"
        case .french: "recette"
        case .german: "Rezept"
        case .italian: "ricetta"
        case .portuguese: "receita"
        case .english: "recipe"
        }
        // DuckDuckGo doesn't track what is searched, but can't be reached from mainland China.
        var parts = URLComponents(string: region == "CN" ? "https://cn.bing.com/search" : "https://duckduckgo.com/")
        parts?.queryItems = [URLQueryItem(name: "q", value: "\(dish) \(word)")]
        return parts?.url
    }
}

/// A recipe to look at before cooking: a draft, or one that is already saved.
struct RecipeToCheck: Hashable {
    var draft: RecipeDraft
    var recipeID: UUID?
    /// What the cook searched for, to find the recipe by that name next time.
    var query = ""
}

/// Gets a recipe from a link, a page or the on-device model, and shows how it's going.
@MainActor
@Observable
final class DishFinder {
    enum Phase: Equatable {
        case idle
        case working(title: String, message: String)
        case failed(String)
    }

    private(set) var phase = Phase.idle
    let generator: any RecipeGenerating
    private let pages: any RecipePageReading
    private var running: Task<RecipeDraft?, Never>?

    init(generator: any RecipeGenerating, pages: any RecipePageReading = RecipePageReader()) {
        self.generator = generator
        self.pages = pages
    }

    var isWorking: Bool { if case .working = phase { true } else { false } }

    func write(_ dish: String) async -> RecipeDraft? {
        await run(String(localized: "Writing \(dish)…"), String(localized: "Step by step on your iPhone. This takes about half a minute.")) { [generator] in
            try await generator.recipe(fromText: dish)
        }
    }

    func read(_ link: URL) async -> RecipeDraft? {
        await run(String(localized: "Reading the recipe…"), String(localized: "Its steps stay in the author's words.")) { [generator, pages] in
            try await generator.recipe(from: pages.recipe(from: link))
        }
    }

    /// The page the cook has open in the app.
    func read(html: String, url: URL) async -> RecipeDraft? {
        await run(String(localized: "Reading the recipe…"), String(localized: "Its steps stay in the author's words.")) { [generator] in
            guard let source = RecipePageReader.recipe(html: html, url: url) else { throw RecipePageError.noRecipe }
            return try await generator.recipe(from: source)
        }
    }

    func cancel() {
        running?.cancel()
        running = nil
        phase = .idle
    }

    func clearFailure() { if case .failed = phase { phase = .idle } }

    private func run(_ title: String, _ message: String, _ work: @escaping @Sendable () async throws -> RecipeDraft) async -> RecipeDraft? {
        running?.cancel()
        phase = .working(title: title, message: message)
        let task = Task { () -> RecipeDraft? in
            do {
                let draft = try await work().fillingIn()
                try Task.checkCancellation()
                self.phase = .idle
                return draft
            } catch {
                // Cancelled work has already been cleared, or replaced by newer work.
                if !Task.isCancelled, !(error is CancellationError) { self.phase = .failed(CaptureViewModel.message(for: error)) }
                return nil
            }
        }
        running = task
        return await task.value
    }
}

extension RecipeDraft {
    /// Minutes on the day, with steps overlapping where they can.
    var totalMinutes: Int? {
        let left = steps.allSatisfy(\.isAhead) ? [] : Set(steps.filter(\.isAhead).map(\.id))
        let dish = UUID(), now = Date(timeIntervalSinceReferenceDate: 0)
        let onTheDay = steps.filter { !left.contains($0.id) }.map {
            SchedulerStep(id: $0.id, dishID: dish, durationMin: $0.durationMin, activeMin: $0.activeMin, equipment: $0.equipment,
                          dependsOn: $0.dependsOn.filter { !left.contains($0) }, canHoldMin: $0.canHoldMin)
        }
        let kitchen = Kitchen(equipment: Dictionary(uniqueKeysWithValues: EquipmentKind.allCases.map { ($0, 4) }))
        guard !onTheDay.isEmpty, let plan = try? CookScheduler().plan(steps: onTheDay, kitchen: kitchen, serveAt: nil, now: now) else { return nil }
        return Int((plan.serveAt.timeIntervalSince(plan.startAt) / 60).rounded())
    }
}
