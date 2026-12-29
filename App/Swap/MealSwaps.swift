import CookFlowCore
import Foundation
import SwiftData

/// Which ingredients are replaced, for one meal or always. The recipe keeps the original.
@MainActor
enum MealSwaps {
    static func key(_ ingredient: Ingredient) -> String { UnitNormalizer.nameKey(ingredient.name) }

    /// This meal's swap, or else what the recipe always uses.
    static func current(for ingredient: Ingredient, in recipe: Recipe, session: CookSession?) -> IngredientSwap? {
        session?.swaps(for: recipe)[key(ingredient)] ?? ingredient.replacement.first
    }

    /// `swap` nil goes back to the original ingredient.
    static func set(_ swap: IngredientSwap?, always: Bool = false, for ingredient: Ingredient, in recipe: Recipe, session: CookSession?, context: ModelContext) {
        let key = key(ingredient)
        let before = current(for: ingredient, in: recipe, session: session)
        session?.swaps.removeAll { $0.recipeID == recipe.id && $0.ingredientKey == key }
        if let swap {
            if always || session == nil { ingredient.replacement = [swap] } else { session?.swaps.append(MealSwap(recipeID: recipe.id, ingredientKey: key, swap: swap)) }
        } else {
            ingredient.replacement = []
        }
        if let session { moveTicks(from: names(before, or: ingredient), to: names(swap, or: ingredient), in: session) }
        try? context.save()
    }

    private static func names(_ swap: IngredientSwap?, or ingredient: Ingredient) -> [String] {
        swap.map { $0.parts.map { UnitNormalizer.nameKey($0.name) } } ?? [key(ingredient)]
    }

    /// If the original was ticked to buy, its replacement is what to buy now.
    private static func moveTicks(from old: [String], to new: [String], in session: CookSession) {
        guard old != new, old.contains(where: session.itemsToBuy.contains) else { return }
        // Another dish may still need it.
        let stillNeeded = Set((session.recipes ?? []).flatMap { recipe in
            recipe.orderedIngredients.flatMap { names(current(for: $0, in: recipe, session: session), or: $0) }
        })
        session.itemsToBuy.removeAll { old.contains($0) && !stillNeeded.contains($0) }
        session.itemsToBuy.append(contentsOf: new.filter { !session.itemsToBuy.contains($0) })
    }
}

extension CookSession {
    /// Name key → this meal's swap.
    func swaps(for recipe: Recipe) -> [String: IngredientSwap] {
        Dictionary(swaps.filter { $0.recipeID == recipe.id }.map { ($0.ingredientKey, $0.swap) }, uniquingKeysWith: { _, last in last })
    }
}

/// "Use ½ tbsp lime juice instead of tamarind paste." on the steps that need it, so the
/// cook isn't told to add something they don't have.
@MainActor
enum SwapNotes {
    /// Step id → the note to read after the step.
    static func byStep(_ recipe: Recipe, session: CookSession?) -> [UUID: String] {
        let scale = Double(session?.servings(for: recipe) ?? recipe.servings) / Double(max(recipe.servings, 1))
        let steps = recipe.orderedSteps
        var notes: [UUID: [String]] = [:]
        for ingredient in recipe.orderedIngredients {
            guard let swap = MealSwaps.current(for: ingredient, in: recipe, session: session) else { continue }
            let note = text(swap, insteadOf: ingredient.name, scale: scale)
            let named = steps.filter { mentions(ingredient.name, in: $0.text + " " + $0.quickText) }
            // "Add the sauce" doesn't name it: say it before anything is cooked.
            for step in named.isEmpty ? Array(steps.prefix(1)) : named { notes[step.id, default: []].append(note) }
        }
        return notes.mapValues { $0.joined(separator: " ") }
    }

    static func text(_ swap: IngredientSwap, insteadOf name: String, scale: Double) -> String {
        swap.isLeaveOut ? String(localized: "Leave out the \(name).") : String(localized: "Use \(swap.text(scale: scale)) instead of \(name).")
    }

    private static let general: Set<String> = ["sauce", "paste", "powder", "fresh", "ground", "dried", "toasted", "juice", "wine", "vinegar", "sliced", "peeled", "boneless", "neutral", "salsa", "pasta", "poudre", "polvo"]

    static func mentions(_ name: String, in text: String) -> Bool {
        let name = DishName.key(name.components(separatedBy: ",")[0]), text = DishName.key(text)
        guard !name.isEmpty else { return false }
        if text.contains(name) { return true }
        // "Stir in the oyster sauce" for "Premium oyster sauce"; "tamarind" for "tamarind paste".
        return !DishName.isCompact(name) && name.split(separator: " ").contains { $0.count >= 4 && !general.contains(String($0)) && text.contains($0) }
    }
}
