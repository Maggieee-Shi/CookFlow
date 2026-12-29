import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

@Suite("An author's recipe")
struct SourceRecipeTests {
    @Test("a full pasted recipe is recognised in several languages", arguments: [
        "Beef stew\nServes 4\nIngredients\n600 g beef\n2 onions\nMethod\n1. Brown the beef.\n2. Simmer for 2 hours.",
        "红烧肉\n4人份\n食材\n500 g 五花肉\n30 g 冰糖\n做法\n1、五花肉切块。\n2、小火炖75分钟。",
        "Tortilla\nPara 4 personas\nIngredientes\n6 huevos\n500 g patatas\nPreparación\n1. Fríe las patatas.\n2. Añade los huevos.",
    ])
    func full(text: String) throws {
        let source = try #require(SourceRecipe(text: text))
        #expect(source.ingredients.count >= 2 && source.steps.count == 2)
        #expect(source.servings == 4)
        #expect(source.isComplete)
    }

    @Test("a dish name, a menu line or prose isn't a full recipe", arguments: ["鸡肉炒饭", "Ribeye crying tiger\ncognac, tamarind", "Fry the garlic then add the greens and cook for three minutes."])
    func notFull(text: String) {
        #expect(SourceRecipe(text: text) == nil)
    }

    @Test("new details survive saving and editing again")
    @MainActor func roundTrip() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let swap = IngredientSwap(parts: [.init("lime juice", 0.5, "tbsp"), .init("brown sugar", 0.5, "tbsp")], effect: "Sharper")
        var draft = RecipeDraft(title: "Crying tiger", source: .link, ingredients: [IngredientDraft(name: "Tamarind", quantity: 1, unit: "tbsp", swaps: [swap])],
                                steps: [StepDraft(text: "Salt it", durationMin: 600, activeMin: 5, doneWhen: "dry", why: "it browns", isAhead: true, quickText: "45 minutes")])
        draft.sourceURL = "https://example.com"; draft.sourceName = "Example"; draft.searchNames = ["เสือร้องไห้"]
        let recipe = try draft.save(into: container.mainContext, updating: nil)
        let again = RecipeDraft(recipe: recipe)
        #expect(again.ingredients[0].swaps == [swap])
        #expect(again.steps[0].isAhead && again.steps[0].quickText == "45 minutes" && again.steps[0].doneWhen == "dry" && again.steps[0].why == "it browns")
        #expect(again.sourceURL == "https://example.com" && again.sourceName == "Example" && again.searchNames == ["เสือร้องไห้"])
    }

    @Test("a swap reads as amounts, scaled")
    func swapText() {
        let swap = IngredientSwap(parts: [.init("lime juice", 0.5, "tbsp"), .init("sugar", 0.5, "tbsp")])
        #expect(swap.text() == "½ tbsp lime juice + ½ tbsp sugar")
        #expect(swap.text(scale: 2) == "1 tbsp lime juice + 1 tbsp sugar")
        #expect(IngredientSwap(parts: []).isLeaveOut)
    }
}
