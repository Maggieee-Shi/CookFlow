import CookFlowCore
import Foundation
import Observation
import SwiftData

/// "Does this look right?": a recipe before it goes into tonight's plan.
@MainActor
@Observable
final class RecipeCheckModel {
    struct Choice: Equatable {
        var swap: IngredientSwap
        var always: Bool
    }

    let draft: RecipeDraft
    /// The saved recipe, if it already is one.
    let existing: Recipe?
    let minutes: Int?
    private let query: String
    /// Position of the ingredient → what is used instead.
    private(set) var choices: [Int: Choice] = [:]

    init(_ item: RecipeToCheck, recipes: [Recipe]) {
        var draft = item.draft
        draft.ingredients.removeAll { $0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        // The same page or starter recipe again: use the saved one, with any changes made to it.
        let found = recipes.first { recipe in
            recipe.id == item.recipeID || (draft.sourceURL != nil && recipe.sourceURL == draft.sourceURL)
                || (draft.source == .starter && recipe.source == .starter && recipe.title == draft.title)
        }
        if let found { draft = RecipeDraft(recipe: found) }
        self.draft = draft
        existing = found
        query = item.query
        minutes = draft.totalMinutes
        for (index, ingredient) in draft.ingredients.enumerated() {
            if let swap = ingredient.replacement.first { choices[index] = Choice(swap: swap, always: true) }
        }
    }

    enum Origin: Equatable { case yours, starter, ai, site(String, URL?) }

    var origin: Origin {
        if let link = draft.sourceURL.flatMap(URL.init(string:)) { return .site(draft.sourceName.isEmpty ? link.host() ?? "" : draft.sourceName, link) }
        if draft.source == .starter { return .starter }
        if draft.source == .ai { return .ai }
        return .yours
    }

    var stepRows: [RecipeDetailViewModel.StepRow] {
        draft.steps.enumerated().map { index, step in
            .init(id: index, number: index + 1, text: step.text, meta: StepMeta.text(for: step), doneWhen: step.doneWhen, why: step.why, isAhead: step.isAhead)
        }
    }

    func choose(_ swap: IngredientSwap, always: Bool, at index: Int) { choices[index] = Choice(swap: swap, always: always) }
    func undo(at index: Int) { choices[index] = nil }

    /// Saves the recipe if it's new and puts it in tonight's plan, with this meal's swaps.
    /// While a meal is cooking it needs `midCook`, the cook's answer.
    func addToTonight(sessions: [CookSession], midCook: MidCookChoice? = nil, context: ModelContext, now: Date = Date()) throws -> RecipeDetailViewModel.AddResult {
        let cooking = MidCook.session(in: sessions, now: now)
        if cooking != nil, midCook == nil { return .alreadyCooking }
        let tonight = midCook == .join ? cooking ?? Tonight.editablePlan(in: sessions, now: now) : Tonight.editablePlan(in: sessions, now: now)
        let isPlanned = existing.map { recipe in (tonight?.recipes ?? []).contains { $0.id == recipe.id } } ?? false
        // Checked first, so a full plan doesn't leave an unasked-for recipe behind.
        if !isPlanned, (tonight?.recipes ?? []).count >= RecipeDetailViewModel.maxDishesTonight { return .full }
        let recipe = try save(in: context)
        let result: RecipeDetailViewModel.AddResult
        do {
            result = try RecipeDetailViewModel(recipe: recipe).addToTonight(sessions: sessions, midCook: midCook, context: context, now: now)
        } catch {
            // It couldn't be cooked, so don't leave an unasked-for recipe behind.
            if existing == nil { context.delete(recipe); try? context.save() }
            throw error
        }
        let session = Tonight.session(in: recipe.cookSessions ?? [], now: now)
        for (index, ingredient) in recipe.orderedIngredients.enumerated() {
            let choice = choices[index]
            if choice != nil || MealSwaps.current(for: ingredient, in: recipe, session: session) != nil {
                MealSwaps.set(choice?.swap, always: choice?.always ?? false, for: ingredient, in: recipe, session: session, context: context)
            }
        }
        return result
    }

    func save(in context: ModelContext) throws -> Recipe {
        let recipe: Recipe
        if let existing { recipe = existing } else {
            var reviewed = draft
            reviewed.isAIDraft = false
            recipe = try reviewed.save(into: context, updating: nil)
        }
        // Searched for as "鸡肉炒饭", saved as "Chicken fried rice": find it by both.
        let names = [recipe.title] + recipe.searchNames
        if !query.isEmpty, !names.contains(where: { DishName.likeness(query, $0) >= 0.8 }) { recipe.searchNames.append(query) }
        try context.save()
        return recipe
    }
}
