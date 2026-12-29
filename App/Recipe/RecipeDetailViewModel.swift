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
        var doneWhen = ""
        var why = ""
        var isAhead = false
    }

    enum AddResult: Equatable {
        case added, alreadyAdded, full
        /// A meal is cooking and nothing changed yet: ask what to do with this dish.
        case alreadyCooking
    }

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

    /// Swaps for one meal, chosen before the dish is in a plan; `addToTonight` takes them along.
    private(set) var pendingSwaps: [String: IngredientSwap] = [:]

    func swap(for ingredient: Ingredient, session: CookSession?) -> IngredientSwap? {
        pendingSwaps[MealSwaps.key(ingredient)] ?? MealSwaps.current(for: ingredient, in: recipe, session: session)
    }

    /// `session`: tonight's meal if this dish is in it.
    func setSwap(_ swap: IngredientSwap?, always: Bool = false, at index: Int, session: CookSession?, context: ModelContext) {
        let ingredient = recipe.orderedIngredients[index]
        pendingSwaps[MealSwaps.key(ingredient)] = nil
        if let swap, !always, session == nil {
            pendingSwaps[MealSwaps.key(ingredient)] = swap
        } else {
            MealSwaps.set(swap, always: always, for: ingredient, in: recipe, session: session, context: context)
        }
    }

    var origin: RecipeCheckModel.Origin {
        if let link = recipe.sourceURL.flatMap(URL.init(string:)) { return .site(recipe.sourceName.isEmpty ? link.host() ?? "" : recipe.sourceName, link) }
        return recipe.source == .ai ? .ai : recipe.source == .starter ? .starter : .yours
    }

    var stepRows: [StepRow] { stepRows(session: nil) }

    func stepRows(session: CookSession?) -> [StepRow] {
        let notes = SwapNotes.byStep(recipe, session: session)
        return recipe.orderedSteps.enumerated().map { index, step in
            StepRow(id: index, number: index + 1, text: [step.text, notes[step.id] ?? ""].filter { !$0.isEmpty }.joined(separator: " "), meta: StepMeta.text(for: StepDraft(step)),
                    doneWhen: step.doneWhen, why: step.why, isAhead: step.isAhead)
        }
    }

    static func meta(for step: Step) -> String { StepMeta.text(for: StepDraft(step)) }

    // MARK: Tonight

    /// Tonight's meal (see `Tonight`).
    static func tonightSession(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        Tonight.session(in: sessions, now: now)
    }

    func isInTonight(_ sessions: [CookSession]) -> Bool {
        Self.tonightSession(in: sessions)?.recipes?.contains { $0.id == recipe.id } ?? false
    }

    /// Adds this recipe, at the chosen servings, to tonight's plan, starting a plan if
    /// there is none. While a meal is cooking it needs `midCook`, the cook's answer.
    @discardableResult
    func addToTonight(sessions: [CookSession], midCook: MidCookChoice? = nil, context: ModelContext, now: Date = Date()) throws -> AddResult {
        let session: CookSession
        if let cooking = MidCook.session(in: sessions, now: now), midCook != .startNew {
            guard midCook == .join else { return .alreadyCooking }
            let dishes = cooking.recipes ?? []
            if dishes.contains(where: { $0.id == recipe.id }) { return .alreadyAdded }
            guard dishes.count < Self.maxDishesTonight else { return .full }
            try MidCook.join(recipe, servings: servings, to: cooking, context: context, now: now)
            try takeSwaps(to: cooking, context: context)
            return .added
        }
        if midCook == .startNew { try MidCook.stop(sessions, context: context) }
        if midCook != .startNew, let existing = Tonight.editablePlan(in: sessions, now: now) {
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
        try takeSwaps(to: session, context: context)
        return .added
    }

    private func takeSwaps(to session: CookSession, context: ModelContext) throws {
        for ingredient in recipe.orderedIngredients {
            guard let swap = pendingSwaps[MealSwaps.key(ingredient)] else { continue }
            MealSwaps.set(swap, for: ingredient, in: recipe, session: session, context: context)
        }
        pendingSwaps = [:]
        try context.save()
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

/// "15 min · hands-on", "45 min · hands-off · burner", "12 h · 5 min hands-on".
enum StepMeta {
    static func text(for step: StepDraft) -> String {
        var parts = [duration(step.durationMin)]
        switch step.activeMin {
        case 0: parts.append(String(localized: "hands-off"))
        case step.durationMin: parts.append(String(localized: "hands-on"))
        default: parts.append(String(localized: "\(step.activeMin) min hands-on"))
        }
        if let equipment = step.equipment { parts.append(equipment.displayName) }
        return parts.joined(separator: " · ")
    }

    /// "45 min", and from two hours up "2 h" or "2 h 30 min".
    static func duration(_ minutes: Int) -> String {
        guard minutes >= 120 else { return String(localized: "\(minutes) min") }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? String(localized: "\(hours) h") : String(localized: "\(hours) h \(rest) min")
    }
}

extension StepDraft {
    /// A saved step's own values, without what it waits for.
    init(_ step: Step) {
        self.init(id: step.id, text: step.text, durationMin: step.durationMin, activeMin: step.activeMin, equipment: step.equipment,
                  canHoldMin: step.canHoldMin, doneWhen: step.doneWhen, why: step.why, isAhead: step.isAhead, quickText: step.quickText, quickMinutes: step.quickMinutes)
    }
}
