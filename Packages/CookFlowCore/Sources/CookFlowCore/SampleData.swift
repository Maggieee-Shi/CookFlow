import Foundation
import SwiftData

/// Three sample recipes (the spec's rice, braise and stir-fry), for DEBUG builds and previews.
public enum SampleData {
    /// Inserts the samples if the store has no recipes yet. Returns how many it inserted.
    @discardableResult
    public static func seedIfEmpty(_ context: ModelContext) throws -> Int {
        guard try context.fetchCount(FetchDescriptor<Recipe>()) == 0 else { return 0 }
        let recipes = insertRecipes(into: context)
        try context.save()
        return recipes.count
    }

    /// Inserts the three sample recipes and returns them, rice first.
    @discardableResult
    public static func insertRecipes(into context: ModelContext) -> [Recipe] {
        [rice(context), braise(context), stirFry(context)]
    }

    private static func rice(_ context: ModelContext) -> Recipe {
        let recipe = Recipe(title: "Steamed jasmine rice", emoji: "🍚", servings: 4, tags: ["side", "rice"], source: .text)
        context.insert(recipe)
        recipe.ingredients = [
            Ingredient(order: 0, name: "Jasmine rice", emoji: "🍚", quantity: 300, unit: "g", category: .pantry),
            Ingredient(order: 1, name: "Water", emoji: "💧", quantity: 450, unit: "ml", category: .other),
        ]
        let wash = Step(order: 0, text: "Rinse the rice until the water runs clear.", durationMin: 5, activeMin: 5)
        let cook = Step(
            order: 1, text: "Cook in the rice cooker with the water.",
            durationMin: 40, activeMin: 1, equipment: .riceCooker, canHoldMin: 15
        )
        recipe.steps = [wash, cook]
        cook.dependsOn = [wash]
        return recipe
    }

    private static func braise(_ context: ModelContext) -> Recipe {
        let recipe = Recipe(title: "Red-braised pork belly", emoji: "🐷", servings: 4, tags: ["main", "pork"], source: .text)
        context.insert(recipe)
        recipe.ingredients = [
            Ingredient(order: 0, name: "Pork belly", emoji: "🥩", quantity: 600, unit: "g", category: .meat),
            Ingredient(order: 1, name: "Soy sauce", emoji: "🫙", quantity: 3, unit: "tbsp", category: .pantry),
            Ingredient(order: 2, name: "Rock sugar", emoji: "🍬", quantity: 30, unit: "g", category: .pantry),
            Ingredient(order: 3, name: "Ginger", emoji: "🫚", quantity: 3, unit: "slice", category: .produce),
            Ingredient(order: 4, name: "Star anise", emoji: "⭐", quantity: 2, unit: nil, category: .pantry, isOptional: true),
        ]
        let prep = Step(order: 0, text: "Cut the pork into cubes and slice the ginger.", durationMin: 15, activeMin: 15)
        let sear = Step(
            order: 1, text: "Sear the pork and melt the sugar until amber.",
            durationMin: 8, activeMin: 8, equipment: .burner
        )
        let simmer = Step(
            order: 2, text: "Add soy sauce, ginger and water; cover and simmer.",
            durationMin: 45, activeMin: 2, equipment: .burner, canHoldMin: 20
        )
        recipe.steps = [prep, sear, simmer]
        sear.dependsOn = [prep]
        simmer.dependsOn = [sear]
        return recipe
    }

    private static func stirFry(_ context: ModelContext) -> Recipe {
        let recipe = Recipe(title: "Garlic bok choy stir-fry", emoji: "🥬", servings: 2, tags: ["side", "vegetable"], source: .text)
        context.insert(recipe)
        recipe.ingredients = [
            Ingredient(order: 0, name: "Bok choy", emoji: "🥬", quantity: 400, unit: "g", category: .produce),
            Ingredient(order: 1, name: "Garlic", emoji: "🧄", quantity: 3, unit: "clove", category: .produce),
            Ingredient(order: 2, name: "Oyster sauce", emoji: "🫙", quantity: 1, unit: "tbsp", category: .pantry),
        ]
        let chop = Step(order: 0, text: "Wash and halve the bok choy; mince the garlic.", durationMin: 10, activeMin: 10)
        let fry = Step(
            order: 1, text: "Stir-fry the garlic, then the bok choy, on high heat with the sauce.",
            durationMin: 5, activeMin: 5, equipment: .burner, canHoldMin: 2
        )
        recipe.steps = [chop, fry]
        fry.dependsOn = [chop]
        return recipe
    }
}
