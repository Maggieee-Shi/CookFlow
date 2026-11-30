import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

@Suite("Amount parsing")
struct AmountParserTests {
    @Test("reads what cooks type", arguments: [
        ("600 g", 600.0, "g" as String?), ("1½ tbsp", 1.5, "tbsp"), ("1 1/2 cups", 1.5, "cups"), ("2", 2.0, nil),
        ("0.5 kg", 0.5, "kg"), ("¾ tsp", 0.75, "tsp"), ("3 cloves", 3.0, "cloves"), ("  2   slices ", 2.0, "slices"),
        ("1/3 cup", 1.0 / 3.0, "cup"), ("2,5 l", 2.5, "l"),
    ])
    func parses(text: String, quantity: Double, unit: String?) {
        let amount = AmountParser.parse(text)
        #expect(abs(amount.quantity - quantity) < 0.0001)
        #expect(amount.unit == unit)
    }

    @Test("words with no number are a unit with no quantity")
    func wordsOnly() {
        #expect(AmountParser.parse("pinch") == AmountParser.Amount(quantity: 0, unit: "pinch"))
        #expect(AmountParser.parse("to taste") == AmountParser.Amount(quantity: 0, unit: "to taste"))
    }

    @Test("blank text is nothing")
    func blank() {
        #expect(AmountParser.parse("   ") == AmountParser.Amount(quantity: 0, unit: nil))
    }

    @Test("formatting then parsing gives back the same amount", arguments: [(1.5, "tbsp"), (600, "g"), (3, "clove")])
    func roundTrip(quantity: Double, unit: String) {
        let text = AmountFormatter.format(quantity: quantity, unit: unit, scale: 1)
        #expect(abs(AmountParser.parse(text).quantity - quantity) < 0.0001)
    }
}

@MainActor
@Suite("Recipe draft")
struct RecipeDraftTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
    }

    @Test("a draft made from a recipe has its fields, ingredients and steps in order")
    func fromRecipe() throws {
        let pork = try #require(SampleData.insertRecipes(into: context).first { $0.title.contains("pork") })
        let draft = RecipeDraft(recipe: pork)
        #expect(draft.title == pork.title)
        #expect(draft.emoji == "🐷")
        #expect(draft.servings == 4)
        #expect(draft.ingredients.map(\.name) == pork.orderedIngredients.map(\.name))
        #expect(draft.steps.map(\.id) == pork.orderedSteps.map(\.id))
        #expect(draft.steps[1].dependsOn == [draft.steps[0].id])
        #expect(draft.steps[2].equipment == .burner)
        #expect(!draft.isAIDraft)
    }

    @Test("saving a new draft creates a recipe with ingredients, steps and dependencies")
    func saveNew() throws {
        var draft = RecipeDraft.blank()
        draft.title = "Egg fried rice"
        draft.emoji = "🍳"
        draft.ingredients = [IngredientDraft(name: "Rice", emoji: "🍚", quantity: 300, unit: "g", category: .pantry), IngredientDraft(name: "  ", quantity: 1, unit: nil)]
        let a = StepDraft(text: "Beat eggs", durationMin: 2, activeMin: 2)
        var b = StepDraft(text: "Fry", durationMin: 6, activeMin: 6, equipment: .wok)
        b.dependsOn = [a.id]
        draft.steps = [a, b]

        let recipe = try draft.save(into: context, updating: nil)
        #expect(recipe.title == "Egg fried rice")
        #expect(recipe.emoji == "🍳")
        #expect(recipe.orderedIngredients.map(\.name) == ["Rice"])  // blank rows are dropped
        #expect(recipe.orderedSteps.map(\.text) == ["Beat eggs", "Fry"])
        #expect(recipe.orderedSteps[1].dependsOn?.map(\.id) == [recipe.orderedSteps[0].id])
        #expect(recipe.orderedSteps[1].equipment == .wok)
        #expect(try context.fetchCount(FetchDescriptor<Recipe>()) == 1)
    }

    @Test("saving over an existing recipe updates, reorders, adds and removes children")
    func saveExisting() throws {
        let rice = try #require(SampleData.insertRecipes(into: context).first { $0.title.contains("rice") })
        var draft = RecipeDraft(recipe: rice)
        draft.title = "Fluffy rice"
        draft.steps[1].durationMin = 35
        draft.steps.append(StepDraft(text: "Rest", durationMin: 10, dependsOn: [draft.steps[1].id]))
        draft.ingredients.removeLast()  // water
        draft.ingredients.append(IngredientDraft(name: "Salt", quantity: 0, unit: "pinch", category: .pantry))

        let saved = try draft.save(into: context, updating: rice)
        #expect(saved === rice)
        #expect(rice.title == "Fluffy rice")
        #expect(rice.orderedSteps.map(\.durationMin) == [5, 35, 10])
        #expect(rice.orderedSteps[2].dependsOn?.map(\.id) == [rice.orderedSteps[1].id])
        #expect(rice.orderedIngredients.map(\.name) == ["Jasmine rice", "Salt"])
        #expect(try context.fetchCount(FetchDescriptor<Ingredient>(predicate: #Predicate { $0.name == "Water" })) == 0)
    }

    @Test("dependencies on a removed step are dropped when saving")
    func danglingDependency() throws {
        var draft = RecipeDraft.blank()
        draft.title = "X"
        let ghost = UUID()
        draft.steps = [StepDraft(text: "Only", durationMin: 5, dependsOn: [ghost])]
        let recipe = try draft.save(into: context, updating: nil)
        #expect(recipe.orderedSteps[0].dependsOn?.isEmpty ?? true)
    }
}
