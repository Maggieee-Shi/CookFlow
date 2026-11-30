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

    var servingsText: String { servings == 1 ? "1 serving" : "\(servings) servings" }

    // MARK: Rows

    var ingredientRows: [IngredientRow] {
        recipe.orderedIngredients.enumerated().map { index, ingredient in
            var amount = AmountFormatter.format(quantity: ingredient.quantity, unit: ingredient.unit, scale: scale)
            if ingredient.isOptional { amount = amount.isEmpty ? "optional" : "\(amount) · optional" }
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
        var parts = ["\(step.durationMin) min"]
        switch step.activeMin {
        case 0: parts.append("hands-off")
        case step.durationMin: parts.append("hands-on")
        default: parts.append("\(step.activeMin) min hands-on")
        }
        if let equipment = step.equipment { parts.append(equipment.displayName) }
        return parts.joined(separator: " · ")
    }

    // MARK: Tonight

    /// The meal plan being put together: the newest planned session.
    static func tonightSession(in sessions: [CookSession]) -> CookSession? {
        sessions.filter { $0.status == .planned }.max { $0.createdAt < $1.createdAt }
    }

    func isInTonight(_ sessions: [CookSession]) -> Bool {
        Self.tonightSession(in: sessions)?.recipes?.contains { $0.id == recipe.id } ?? false
    }

    /// Adds this recipe, at the chosen servings, to tonight's plan, starting a plan if
    /// there is none.
    @discardableResult
    func addToTonight(sessions: [CookSession], context: ModelContext, now: Date = Date()) throws -> AddResult {
        let session: CookSession
        if let existing = Self.tonightSession(in: sessions) {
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
