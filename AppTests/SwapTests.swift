import CookFlowCore
import Foundation
import Shopping
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Swapping ingredients")
struct SwapTests {
    let container: ModelContainer
    let context: ModelContext
    let recipe: Recipe
    let session: CookSession

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        recipe = try RecipeDraft(
            title: "Dip", servings: 2,
            ingredients: [IngredientDraft(name: "Tamarind paste", quantity: 1, unit: "tbsp", category: .pantry), IngredientDraft(name: "Oyster sauce", quantity: 2, unit: "tbsp", category: .pantry)],
            steps: [StepDraft(text: "Heat the pan.", durationMin: 2), StepDraft(text: "Stir in the tamarind.", durationMin: 1)]
        ).save(into: context, updating: nil)
        session = CookSession(targetServeAt: nil)
        context.insert(session)
        session.recipes = [recipe]
        try context.save()
    }

    private var tamarind: Ingredient { recipe.orderedIngredients[0] }
    private var limeSwap: IngredientSwap { SwapTable.shared.swaps(for: "Tamarind paste", quantity: 1, unit: "tbsp")[0] }

    @Test("checked swaps have amounts, an effect and the ingredient's own language")
    func table() throws {
        #expect(limeSwap.text() == "½ tbsp Lime juice + ½ tbsp Brown sugar")
        #expect(!limeSwap.effect.isEmpty && !limeSwap.isAI)
        #expect(SwapTable.shared.swaps(for: "蚝油", quantity: 1, unit: "大勺").first?.names == "海鲜酱 + 生抽")
        #expect(SwapTable.shared.swaps(for: "Dragon scales", quantity: 1, unit: nil).isEmpty)
        // Counted pieces and weights need different maths.
        let cloves = try #require(SwapTable.shared.swaps(for: "Garlic", quantity: 4, unit: "clove").first)
        #expect(cloves.text() == "½ tsp Garlic powder")
        #expect(SwapTable.shared.swaps(for: "Garlic", quantity: 50, unit: "g").isEmpty)
    }

    @Test("dark soy sauce isn't taken for soy sauce, and new allergens are named")
    func allergens() throws {
        #expect(IngredientVocabulary.shared.find("Dark soy sauce")?.entry.id == "dark_soy")
        #expect(IngredientVocabulary.shared.find("fresh lime juice")?.entry.id == "lime_juice")
        #expect(IngredientVocabulary.shared.find("Shrimp")?.entry.id == "shrimp")
        let hoisin = try #require(SwapTable.shared.swaps(for: "Oyster sauce", quantity: 1, unit: "tbsp").first)
        #expect(SwapTable.shared.newAllergens(in: hoisin, insteadOf: "Oyster sauce") == ["sesame"])
    }

    @Test("a swap for tonight changes the shopping list and the step, not the recipe")
    func forTonight() throws {
        MealSwaps.set(limeSwap, for: tamarind, in: recipe, session: session, context: context)
        #expect(tamarind.replacement.isEmpty)
        let lines = IngredientLine.lines(for: recipe, servings: 4, swaps: session.swaps(for: recipe))
        #expect(lines.map(\.name) == ["Lime juice", "Brown sugar", "Oyster sauce"])
        #expect(lines[0].quantity == 1)
        let notes = SwapNotes.byStep(recipe, session: session)
        #expect(notes[recipe.orderedSteps[1].id]?.contains("instead of Tamarind paste") == true)
        #expect(notes[recipe.orderedSteps[0].id] == nil)

        MealSwaps.set(nil, for: tamarind, in: recipe, session: session, context: context)
        #expect(session.swaps.isEmpty)
        #expect(SwapNotes.byStep(recipe, session: session).isEmpty)
    }

    @Test("a swap for always stays with the recipe, and can be undone")
    func always() {
        MealSwaps.set(limeSwap, always: true, for: tamarind, in: recipe, session: session, context: context)
        #expect(MealSwaps.current(for: tamarind, in: recipe, session: nil) == limeSwap)
        #expect(IngredientLine.lines(for: recipe, servings: 2).map(\.name).contains("Lime juice"))
        MealSwaps.set(nil, for: tamarind, in: recipe, session: nil, context: context)
        #expect(tamarind.replacement.isEmpty)
    }

    @Test("an ingredient the steps don't name is mentioned in the first step; left out ones aren't bought")
    func leftOut() {
        let oyster = recipe.orderedIngredients[1]
        MealSwaps.set(IngredientSwap(parts: []), for: oyster, in: recipe, session: session, context: context)
        #expect(SwapNotes.byStep(recipe, session: session)[recipe.orderedSteps[0].id] == "Leave out the Oyster sauce.")
        #expect(IngredientLine.lines(for: recipe, servings: 2, swaps: session.swaps(for: recipe)).map(\.name) == ["Tamarind paste"])
    }

    @Test("a ticked item stays ticked as its replacement")
    func ticks() {
        session.itemsToBuy = [UnitNormalizer.nameKey("Tamarind paste")]
        MealSwaps.set(limeSwap, for: tamarind, in: recipe, session: session, context: context)
        #expect(Set(session.itemsToBuy) == ["lime juice", "brown sugar"])
        MealSwaps.set(nil, for: tamarind, in: recipe, session: session, context: context)
        #expect(session.itemsToBuy == ["tamarind paste"])
    }

    @Test("ingredients read from a page get an emoji and an aisle")
    func filledIn() {
        let draft = RecipeDraft(title: "X", ingredients: ["Chicken boneless, diced", "Garlic powder", "Coriander powder", "Greek yogurt"].map { IngredientDraft(name: $0, quantity: 1, unit: nil) }).fillingIn()
        #expect(draft.ingredients[0].category == .meat && !draft.ingredients[0].emoji.isEmpty)
        #expect(draft.ingredients[1].category == .pantry)
        #expect(draft.ingredients[2].category == .pantry)
        #expect(draft.ingredients[3].category == .dairy)
    }

    @Test("something typed keeps its amount, or takes the original's")
    func typed() {
        #expect(IngredientSwap(typed: "2 tsp vinegar", quantity: 1, unit: "tbsp")?.parts == [.init("Vinegar", 2, "tsp")])
        #expect(IngredientSwap(typed: "lemon juice", quantity: 1, unit: "tbsp")?.parts == [.init("Lemon juice", 1, "tbsp")])
        #expect(IngredientSwap(typed: "  ", quantity: 1, unit: "tbsp") == nil)
    }
}
