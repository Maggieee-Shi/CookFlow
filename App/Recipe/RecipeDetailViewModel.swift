import CookFlowCore
import Foundation
import Observation
import Scheduler
import SwiftData

@MainActor
@Observable
final class RecipeDetailViewModel {
    struct IngredientRow: Identifiable, Equatable {
        let id: Int
        let emoji: String
        let name: String
        let amount: String
    }

    struct StepRow: Identifiable, Equatable {
        let id: Int
        let number: Int
        let text: String
        let meta: String
    }

    enum AddResult: Equatable { case added, alreadyAdded, full }

    /// A meal plan holds at most this many dishes (spec: 2–4 dishes).
    static let maxDishesTonight = 4
    static let servingsRange = 1...24

    let recipe: Recipe
    let minutes: Int?
    private(set) var servings: Int

    init(recipe: Recipe, scheduler: any Scheduling = CookScheduler()) {
        self.recipe = recipe
        self.minutes = recipe.totalMinutes(using: scheduler)
        self.servings = Self.servingsRange.clamped(recipe.servings)
    }

    // MARK: Servings

    var scale: Double { Double(servings) / Double(max(recipe.servings, 1)) }
    var canDecreaseServings: Bool { servings > Self.servingsRange.lowerBound }
    var canIncreaseServings: Bool { servings < Self.servingsRange.upperBound }

    func decreaseServings() { if canDecreaseServings { servings -= 1 } }
    func increaseServings() { if canIncreaseServings { servings += 1 } }

    /// "Cooked 3 times"; nil before the first finished cook.
    var cookedText: String? {
        let count = recipe.finishedCooks.count
        guard count > 0 else { return nil }
        return count == 1 ? String(localized: "Cooked once") : String(localized: "Cooked \(count) times")
    }

    /// Photos from cooking this dish, newest first, for the "Cooked" row.
    var cookedPhotos: [CookedPhoto] {
        recipe.cookPhotos.compactMap { photo in
            photo.image.map { CookedPhoto(id: photo.id, image: $0, takenAt: photo.takenAt) }
        }
    }

    var servingsText: String { servings == 1 ? String(localized: "1 serving") : String(localized: "\(servings) servings") }

    // MARK: Rows

    var ingredientRows: [IngredientRow] {
        recipe.orderedIngredients.enumerated().map { index, ingredient in
            var amount = AmountFormatter.format(quantity: ingredient.quantity, unit: ingredient.unit, scale: scale)
            if ingredient.isOptional { amount = amount.isEmpty ? String(localized: "optional") : String(localized: "\(amount) · optional") }
            return IngredientRow(id: index, emoji: ingredient.displayEmoji, name: ingredient.name, amount: amount)
        }
    }

    var stepRows: [StepRow] {
        recipe.orderedSteps.enumerated().map { index, step in
            StepRow(id: index, number: index + 1, text: step.text, meta: Self.meta(for: step))
        }
    }

    /// "15 min · hands-on", "45 min · hands-off · burner", "40 min · 1 min hands-on · rice cooker".
    static func meta(for step: Step) -> String {
        var parts = [String(localized: "\(step.durationMin) min")]
        switch step.activeMin {
        case 0: parts.append(String(localized: "hands-off"))
        case step.durationMin: parts.append(String(localized: "hands-on"))
        default: parts.append(String(localized: "\(step.activeMin) min hands-on"))
        }
        if let equipment = step.equipment { parts.append(equipment.displayName) }
        return parts.joined(separator: " · ")
    }

    // MARK: Tonight

    /// Tonight's meal (see `Tonight`).
    static func tonightSession(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        Tonight.session(in: sessions, now: now)
    }

    func isInTonight(_ sessions: [CookSession]) -> Bool {
        Self.tonightSession(in: sessions)?.recipes?.contains { $0.id == recipe.id } ?? false
    }

    /// Adds this recipe, at the chosen servings, to tonight's plan, starting a plan if
    /// there is none.
    @discardableResult
    func addToTonight(sessions: [CookSession], context: ModelContext, now: Date = Date()) throws -> AddResult {
        let session: CookSession
        if let existing = Tonight.editablePlan(in: sessions, now: now) {
            session = existing
        } else {
            session = CookSession(targetServeAt: nil, createdAt: now)
            context.insert(session)
        }
        var recipes = session.recipes ?? []
        if recipes.contains(where: { $0.id == recipe.id }) { return .alreadyAdded }
        guard recipes.count < Self.maxDishesTonight else { return .full }
        recipes.append(recipe)
        session.recipes = recipes
        session.setServings(servings, for: recipe)
        try context.save()
        return .added
    }
}

extension ClosedRange where Bound == Int {
    func clamped(_ value: Int) -> Int { Swift.min(Swift.max(value, lowerBound), upperBound) }
}

/// One thumbnail in the recipe's "Cooked N times" row.
struct CookedPhoto: Identifiable, Equatable {
    let id: UUID
    let image: Data
    let takenAt: Date
}
