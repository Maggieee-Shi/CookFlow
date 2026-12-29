import CookFlowCore
import Foundation
import Observation
import Scheduler

/// One of the four soft dish colors, used behind emoji covers.
enum DishTint: Int, CaseIterable, Sendable {
    case one = 1, two, three, four

    /// From the dish's emoji, so a dish keeps its color on every screen and device,
    /// and different emoji usually get different colors.
    static func forEmoji(_ emoji: String) -> DishTint {
        let scalar = emoji.unicodeScalars.first?.value ?? 0
        return DishTint(rawValue: Int(scalar % 4) + 1) ?? .one
    }
}

/// What a library card shows.
struct RecipeCardModel: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let minutes: Int?
    let cover: RecipeCover
    let tint: DishTint
}

/// The "Tonight" card: a planned or running cook session.
struct TonightModel: Equatable, Sendable {
    let emojis: [String]
    let dishCount: Int
    /// Serve time, or when the started plan ends; nil for a plan with neither.
    let readyAt: Date?
}

@MainActor
@Observable
final class LibraryViewModel {
    enum Content: Equatable {
        /// No recipes saved at all.
        case empty
        /// Recipes exist but none match the search.
        case noResults(query: String)
        case recipes([RecipeCardModel])
    }

    var searchText = ""
    private let scheduler: any Scheduling

    init(scheduler: any Scheduling = CookScheduler()) {
        self.scheduler = scheduler
    }

    /// `recipes` in display order (the view's query sorts newest first).
    func content(for recipes: [Recipe]) -> Content {
        guard !recipes.isEmpty else { return .empty }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = query.isEmpty ? recipes : recipes.filter { Self.matches($0, query: query) }
        guard !matching.isEmpty else { return .noResults(query: query) }
        return .recipes(matching.map(card(for:)))
    }

    func card(for recipe: Recipe) -> RecipeCardModel {
        RecipeCardModel(
            id: recipe.id,
            title: recipe.title,
            minutes: recipe.totalMinutes(using: scheduler),
            cover: recipe.cover,
            tint: DishTint.forEmoji(recipe.emoji)
        )
    }

    /// Tonight's meal (see `Tonight`), if it has any dishes.
    func tonight(from sessions: [CookSession], now: Date = Date()) -> TonightModel? {
        guard let session = Tonight.session(in: sessions, now: now), !(session.recipes ?? []).isEmpty else { return nil }
        let readyAt = session.targetServeAt ?? session.plan.map(\.end).max()
        let recipes = (session.recipes ?? []).sorted { $0.title < $1.title }
        return TonightModel(emojis: recipes.map(\.emoji), dishCount: recipes.count, readyAt: readyAt)
    }

    /// Case- and accent-insensitive match on any of the names or an ingredient.
    static func matches(_ recipe: Recipe, query: String) -> Bool {
        ([recipe.title] + recipe.searchNames).contains { $0.localizedStandardContains(query) }
            || (recipe.ingredients ?? []).contains { $0.name.localizedStandardContains(query) }
    }
}
