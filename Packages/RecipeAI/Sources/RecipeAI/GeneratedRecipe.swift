import FoundationModels

// The shape the on-device model fills in (guided generation). Kept close to what a
// cook writes; `RecipeDraftMapper` cleans it up into a `RecipeDraft`.

@Generable(description: "A home-cooking recipe for one dish")
struct GeneratedRecipe {
    @Guide(description: "Short dish name, like 'Red-braised pork belly'")
    var title: String

    @Guide(description: "One emoji that best shows the dish")
    var emoji: String

    @Guide(description: "How many people it serves; 2 if the text doesn't say", .range(1...12))
    var servings: Int

    @Guide(description: "Every ingredient, in the order they're used, including sauces, oils and seasonings named in the steps", .maximumCount(25))
    var ingredients: [GeneratedIngredient]

    @Guide(description: "The steps in order", .maximumCount(20))
    var steps: [GeneratedStep]

    @Guide(description: "Common allergens in the dish, lower case: soy, wheat, peanuts, tree nuts, milk, eggs, fish, shellfish, sesame. Empty if none.")
    var allergens: [String]
}

@Generable(description: "One ingredient line")
struct GeneratedIngredient {
    @Guide(description: "Ingredient name, like 'Garlic'")
    var name: String

    @Guide(description: "One emoji for the ingredient, like 🧄 for garlic or 🫙 for a sauce")
    var emoji: String

    @Guide(description: "Amount as a number; 0 if 'to taste'")
    var quantity: Double

    @Guide(description: "Unit like g, ml, tbsp, tsp, cup, clove, slice; empty for a plain count like '2 eggs'")
    var unit: String

    var aisle: GeneratedAisle

    @Guide(description: "True if the recipe says it's optional")
    var optional: Bool
}

@Generable(description: "Where the ingredient is in a grocery store")
enum GeneratedAisle {
    case produce, meat, dairy, pantry, frozen, other
}

@Generable(description: "One cooking step")
struct GeneratedStep {
    @Guide(description: "What to do, as one short sentence")
    var text: String

    @Guide(description: "Total whole minutes the step takes; round up, so 30 seconds is 1", .range(1...480))
    var minutes: Int

    @Guide(description: "Minutes the cook is busy with their hands; 0 while something simmers, bakes or rests on its own", .range(0...480))
    var handsOnMinutes: Int

    var equipment: GeneratedEquipment

    @Guide(description: "True if this step carries on from the step just before it, which most steps do. False only for prep that can happen at the same time as the step before, like chopping vegetables while rice cooks.")
    var continuesFromPreviousStep: Bool

    @Guide(description: "Numbers (starting at 1) of any other earlier steps this one also needs, like the step that made a sauce; usually empty")
    var after: [Int]

    @Guide(description: "For the dish's last step: minutes the finished dish can wait before serving (a braise 20, a stir-fry 2). 0 otherwise.", .range(0...120))
    var canWaitMinutes: Int
}

@Generable(description: "The equipment a step needs")
enum GeneratedEquipment {
    case none, burner, oven, riceCooker, steamer, wok, microwave
}
