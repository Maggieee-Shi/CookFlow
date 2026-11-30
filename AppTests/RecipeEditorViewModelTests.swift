import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Recipe editor view model")
struct RecipeEditorViewModelTests {
    let container: ModelContainer
    let pork: Recipe

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        pork = try #require(SampleData.insertRecipes(into: container.mainContext).first { $0.title.contains("pork") })
    }

    @Test("an existing recipe opens clean and saveable")
    func existingIsValid() {
        let model = RecipeEditorViewModel(recipe: pork)
        #expect(model.title == "Edit recipe")
        #expect(model.issues.isEmpty)
        #expect(model.canSave)
    }

    @Test("a blank recipe needs a name and a step")
    func blankNeedsNameAndStep() {
        let model = RecipeEditorViewModel(draft: .blank())
        #expect(model.title == "New recipe")
        #expect(model.issues.title == "Give the recipe a name.")
        #expect(model.issues.stepsHeader == "Add at least one step.")
        #expect(!model.canSave)
    }

    @Test("hands-on longer than the step is flagged on that step")
    func handsOnTooLong() throws {
        let model = RecipeEditorViewModel(recipe: pork)
        model.draft.steps[1].activeMin = 20
        #expect(model.issues.steps[model.draft.steps[1].id] == "Hands-on time can't be longer than the step.")
        #expect(!model.canSave)
    }

    @Test("a zero-minute step is flagged")
    func zeroMinutes() {
        let model = RecipeEditorViewModel(recipe: pork)
        model.draft.steps[0].durationMin = 0
        model.draft.steps[0].activeMin = 0
        #expect(model.issues.steps[model.draft.steps[0].id] == "A step takes at least 1 minute.")
    }

    @Test("an empty step text is flagged")
    func emptyText() {
        let model = RecipeEditorViewModel(recipe: pork)
        model.draft.steps[2].text = "  "
        #expect(model.issues.steps[model.draft.steps[2].id] == "Describe this step.")
    }

    @Test("a dependency loop is flagged on the header and each step in it")
    func loop() {
        let model = RecipeEditorViewModel(recipe: pork)
        let first = model.draft.steps[0].id, second = model.draft.steps[1].id
        model.toggleDependency(of: first, on: second)
        #expect(model.issues.stepsHeader?.contains("loop") == true)
        #expect(model.issues.steps[first] != nil)
        #expect(model.issues.steps[second] != nil)
        model.toggleDependency(of: first, on: second)
        #expect(model.issues.isEmpty)
    }

    @Test("a new step follows the previous one and opens")
    func addStep() {
        let model = RecipeEditorViewModel(recipe: pork)
        let last = model.draft.steps.last?.id
        model.addStep()
        #expect(model.draft.steps.count == 4)
        #expect(model.draft.steps[3].dependsOn == [last].compactMap { $0 })
        #expect(model.expandedStepID == model.draft.steps[3].id)
    }

    @Test("removing a step unlinks it from steps that depended on it")
    func removeStep() {
        let model = RecipeEditorViewModel(recipe: pork)
        let sear = model.draft.steps[1].id
        model.removeStep(sear)
        #expect(model.draft.steps.count == 2)
        #expect(model.draft.steps.allSatisfy { !$0.dependsOn.contains(sear) })
    }

    @Test("steps move up and down, not past the ends")
    func move() {
        let model = RecipeEditorViewModel(recipe: pork)
        let ids = model.draft.steps.map(\.id)
        model.moveStep(ids[2], by: -1)
        #expect(model.draft.steps.map(\.id) == [ids[0], ids[2], ids[1]])
        model.moveStep(ids[0], by: -1)
        #expect(model.draft.steps.first?.id == ids[0])
        #expect(model.number(of: ids[2]) == 2)
    }

    @Test("dependency labels list step numbers")
    func labels() {
        let model = RecipeEditorViewModel(recipe: pork)
        #expect(model.dependencyLabel(for: model.draft.steps[0]) == "None")
        #expect(model.dependencyLabel(for: model.draft.steps[1]) == "Step 1")
        model.toggleDependency(of: model.draft.steps[2].id, on: model.draft.steps[0].id)
        #expect(model.dependencyLabel(for: model.draft.steps[2]) == "Steps 1, 2")
    }

    @Test("ingredients can be added and removed; amounts parse as typed")
    func ingredients() {
        let model = RecipeEditorViewModel(recipe: pork)
        model.addIngredient()
        model.draft.ingredients[5].name = "Scallion"
        model.draft.ingredients[5].amountText = "2 stalks"
        #expect(model.draft.ingredients[5].quantity == 2)
        #expect(model.draft.ingredients[5].unit == "stalks")
        model.removeIngredient(model.draft.ingredients[0].id)
        #expect(model.draft.ingredients.first?.name == "Soy sauce")
    }

    @Test("AI drafts show the review title and an allergen banner")
    func aiDraft() {
        var draft = RecipeDraft.blank()
        draft.isAIDraft = true
        draft.allergens = ["soy", "wheat"]
        let model = RecipeEditorViewModel(draft: draft)
        #expect(model.title == "Review recipe")
        #expect(model.aiBanner == "Check amounts and times. Contains soy and wheat.")
        draft.allergens = []
        #expect(RecipeEditorViewModel(draft: draft).aiBanner == "Check amounts and times.")
        #expect(RecipeEditorViewModel(recipe: pork).aiBanner == nil)
    }

    @Test("saving writes the changes to SwiftData")
    func save() throws {
        let model = RecipeEditorViewModel(recipe: pork)
        model.draft.title = "Hong shao rou"
        model.draft.steps[2].durationMin = 60
        try model.save(in: container.mainContext)
        #expect(pork.title == "Hong shao rou")
        #expect(pork.orderedSteps[2].durationMin == 60)
        #expect(pork.totalMinutes() == 83)
    }
}
