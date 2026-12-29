import FoundationModels

// The shapes the on-device model fills in (guided generation). For a dish it writes itself,
// order and timing come from the `Stage` outline; for an author's recipe it only sorts the
// ingredients and times the steps. `RecipeDraftMapper` turns them into a `RecipeDraft`.

@Generable(description: "What goes into a dish")
struct GeneratedDish {
    @Guide(description: "Short dish name, like 'Red-braised pork belly'")
    var title: String

    @Guide(description: "One emoji that best shows the dish")
    var emoji: String

    @Guide(description: "How many people it serves; 2 if not said", .range(1...12))
    var servings: Int

    @Guide(description: "Every ingredient, the main ones in the dish's name first. For a sauce or marinade, list the things it is mixed from, never the mixture.", .count(4...13))
    var ingredients: [GeneratedDishIngredient]

    @Guide(description: "Common allergens in the dish, lower case: soy, wheat, peanuts, tree nuts, milk, eggs, fish, shellfish, sesame. Empty if none.")
    var allergens: [String]
}

@Generable(description: "An ingredient and what it's for")
struct GeneratedDishIngredient {
    var item: GeneratedIngredient

    @Guide(description: "main: what the dish is named after. aromatic: garlic, ginger, onion, scallion, lemongrass. spice: dry spices, salt, pepper. marinade: only what the main ingredient sits in before cooking. sauce: what goes into the pan or on top. dip: only a sauce served on the side. dry: flour, sugar, baking powder. wet: eggs, milk, water for baking.")
    var use: IngredientUse
}

@Generable(description: "The ingredients of a recipe, one for each line given")
struct GeneratedIngredientList {
    @Guide(description: "One emoji that best shows the finished dish")
    var dishEmoji: String

    @Guide(description: "One entry for each line, in the same order", .maximumCount(30))
    var ingredients: [GeneratedIngredient]

    @Guide(description: "Common allergens, lower case: soy, wheat, peanuts, tree nuts, milk, eggs, fish, shellfish, sesame. Empty if none.")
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

    @Guide(description: "g, ml, tbsp, tsp, cup, slice; clove only for garlic; empty for a plain count like '2 eggs'")
    var unit: String

    var aisle: GeneratedAisle

    @Guide(description: "True if the recipe says it's optional")
    var optional: Bool
}

@Generable(description: "Where the ingredient is in a grocery store")
enum GeneratedAisle {
    case produce, meat, dairy, pantry, frozen, other
}

@Generable(description: "One step, written for this dish")
struct GeneratedStep {
    @Guide(description: "Only the action: what to do and how, in one to three sentences, with this dish's own ingredients and amounts ")
    var text: String

    @Guide(description: "What the cook sees, hears or measures when the step is done, in a few words")
    var doneWhen: String

    @Guide(description: "The reason given, in one short sentence; empty if none")
    var why: String

    @Guide(description: "The quick version given; empty if none")
    var quickVersion: String
}

@Generable(description: "Timing for every step, in order")
struct GeneratedTimings {
    @Guide(description: "One entry for each step, in the same order", .maximumCount(12))
    var steps: [GeneratedTiming]
}

@Generable(description: "The timing of one step")
struct GeneratedTiming {
    @Guide(description: "The step's number")
    var number: Int

    @Guide(description: "Total whole minutes the step takes; round up, so 30 seconds is 1; overnight is 600", .range(1...1440))
    var minutes: Int

    @Guide(description: "Minutes the cook is busy with their hands; 0 to 2 while something simmers, bakes, marinates, chills or rests on its own", .range(0...240))
    var handsOnMinutes: Int

    var equipment: GeneratedEquipment

    @Guide(description: "True if this step carries on from the step just before it, which most steps do. False only for prep that can happen at the same time as the step before, like making a sauce while meat marinates.")
    var continuesFromPreviousStep: Bool

    @Guide(description: "Numbers of any other earlier steps this one also needs, like the step that made a sauce; usually empty")
    var after: [Int]

    @Guide(description: "For the last step only: minutes the finished dish can wait before serving (a braise 20, a stir-fry 2). 0 otherwise.", .range(0...120))
    var canWaitMinutes: Int
}

@Generable(description: "The equipment a step needs")
enum GeneratedEquipment {
    case none, burner, oven, riceCooker, steamer, wok, microwave
}

extension GeneratedIngredient {
    /// "2 tbsp Fish sauce", or just the name when it's to taste.
    var amountAndName: String {
        quantity > 0 ? "\(quantity.formatted()) \(unit) \(name)".replacing("  ", with: " ") : name
    }
}

/// One idea for a missing ingredient.
@Generable
struct GeneratedSwap {
    @Guide(description: "The other ingredient's name only")
    var name: String
    @Guide(description: "How much to use")
    var quantity: Double
    @Guide(description: "g, ml, tbsp or tsp; empty when counted")
    var unit: String
    @Guide(description: "How the taste changes, in at most 6 words")
    var change: String
}
