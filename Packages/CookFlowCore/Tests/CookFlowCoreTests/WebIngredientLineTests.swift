import Testing
@testable import CookFlowCore

@Suite("Ingredient lines as websites write them")
struct WebIngredientLineTests {
    @Test("spelled-out units, ranges and brackets", arguments: [
        ("1½ lbs. (700 grams) chicken boneless ((Preferably thighs, or breasts))", 1.5, "lb", "Chicken boneless"),
        ("½ cup (120 ml) Greek yogurt ((hung curd))", 0.5, "cup", "Greek yogurt"),
        ("½ to 1 teaspoon Kashmiri red chili powder ((use less for low heat))", 1, "tsp", "Kashmiri red chili powder"),
        ("1 teaspoon garam masala", 1, "tsp", "Garam masala"),
        ("2 Tablespoons of olive oil", 2, "tbsp", "Olive oil"),
        ("2-3 cloves garlic, minced", 3, "cloves", "Garlic, minced"),
        ("1 1/2 cups water", 1.5, "cups", "Water"),
        ("8 ounces spaghetti", 8, "oz", "Spaghetti"),
        ("600g pork belly", 600, "g", "Pork belly"),
    ])
    func line(text: String, quantity: Double, unit: String, name: String) {
        let one = PlainTextRecipeParser.ingredient(text)
        #expect(one.quantity == quantity)
        #expect(one.unit == unit)
        #expect(one.name == name)
    }

    @Test("no unit, no amount, and an unclosed bracket")
    func plain() {
        #expect(PlainTextRecipeParser.ingredient("3 large eggs").name == "Large eggs")
        #expect(PlainTextRecipeParser.ingredient("Salt to taste").quantity == 0)
        #expect(PlainTextRecipeParser.ingredient("1 onion (red").name == "Onion (red")
        #expect(PlainTextRecipeParser.ingredient("1 tsp sugar (optional)").isOptional)
    }

    @Test("an overnight marinade is done ahead, not cooked tonight")
    func overnight() {
        let draft = PlainTextRecipeParser.draft(from: SourceRecipe(title: "X", ingredients: ["1 chicken"], steps: ["Mix the marinade.", "Coat the chicken and marinate overnight.", "Grill 10 minutes."]))
        #expect(draft.steps.map(\.isAhead) == [true, true, false])
        #expect(draft.steps[1].durationMin == 480)
        // As a real page puts it.
        let chilled = PlainTextRecipeParser.step("Mix well. Cover with a cling wrap and refrigerate for minimum of 8 hours and up to 48 hours.", after: nil)
        #expect(chilled.durationMin == 480 && chilled.activeMin == 2 && chilled.equipment == nil)
    }

    @Test("cookware is matched by whole words")
    func cookware() {
        #expect(PlainTextRecipeParser.equipment(for: "peel the potatoes") == nil)
        #expect(PlainTextRecipeParser.equipment(for: "heat a skillet") == .burner)
        #expect(PlainTextRecipeParser.equipment(for: "simmering in the saucepan") == .burner)
    }
}
