import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Recipe detail view model")
struct RecipeDetailViewModelTests {
    let container: ModelContainer
    let pork: Recipe
    let all: [Recipe]

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        all = SampleData.insertRecipes(into: container.mainContext)
        pork = try #require(all.first { $0.title == "Red-braised pork belly" })
    }

    private func sessions() throws -> [CookSession] {
        try container.mainContext.fetch(FetchDescriptor<CookSession>())
    }

    @Test("starts at the recipe's servings with its total time")
    func initial() {
        let model = RecipeDetailViewModel(recipe: pork)
        #expect(model.servings == 4)
        #expect(model.servingsText == "4 servings")
        #expect(model.minutes == 68)
    }

    @Test("ingredient amounts scale with servings")
    func scaling() {
        let model = RecipeDetailViewModel(recipe: pork)
        #expect(model.ingredientRows.map(\.amount) == ["600 g", "3 tbsp", "30 g", "3 slices", "2 · optional"])
        model.decreaseServings(); model.decreaseServings()
        #expect(model.servings == 2)
        #expect(model.ingredientRows.map(\.amount) == ["300 g", "1½ tbsp", "15 g", "1½ slices", "1 · optional"])
        #expect(model.ingredientRows.first?.emoji == "🥩")
    }

    @Test("servings stay between 1 and 24")
    func bounds() {
        let model = RecipeDetailViewModel(recipe: pork)
        for _ in 0..<10 { model.decreaseServings() }
        #expect(model.servings == 1)
        #expect(!model.canDecreaseServings)
        #expect(model.servingsText == "1 serving")
        for _ in 0..<40 { model.increaseServings() }
        #expect(model.servings == 24)
        #expect(!model.canIncreaseServings)
    }

    @Test("steps are numbered with their timing and equipment")
    func steps() {
        let rows = RecipeDetailViewModel(recipe: pork).stepRows
        #expect(rows.map(\.number) == [1, 2, 3])
        #expect(rows.map(\.meta) == ["15 min · hands-on", "8 min · hands-on · burner", "45 min · 2 min hands-on · burner"])
    }

    @Test("a fully hands-off step says so")
    func handsOff() {
        let step = Step(order: 0, text: "Rest", durationMin: 10)
        #expect(RecipeDetailViewModel.meta(for: step) == "10 min · hands-off")
    }

    @Test("Add to tonight starts a plan with this dish at the chosen servings")
    func addCreatesPlan() throws {
        let model = RecipeDetailViewModel(recipe: pork)
        model.decreaseServings()
        #expect(try model.addToTonight(sessions: sessions(), context: container.mainContext) == .added)
        let plan = try #require(try sessions().first)
        #expect(plan.status == .planned)
        #expect(plan.recipes?.map(\.id) == [pork.id])
        #expect(plan.servings(for: pork) == 3)
        #expect(model.isInTonight(try sessions()))
    }

    @Test("adding again reuses the plan and reports it")
    func addTwice() throws {
        let model = RecipeDetailViewModel(recipe: pork)
        try model.addToTonight(sessions: sessions(), context: container.mainContext)
        #expect(try model.addToTonight(sessions: sessions(), context: container.mainContext) == .alreadyAdded)
        let rice = RecipeDetailViewModel(recipe: all[0])
        #expect(try rice.addToTonight(sessions: sessions(), context: container.mainContext) == .added)
        #expect(try sessions().count == 1)
        #expect(try sessions().first?.recipes?.count == 2)
    }

    @Test("a plan holds at most four dishes")
    func full() throws {
        for i in 0..<4 {
            let r = Recipe(title: "Dish \(i)")
            container.mainContext.insert(r)
            try RecipeDetailViewModel(recipe: r).addToTonight(sessions: sessions(), context: container.mainContext)
        }
        #expect(try RecipeDetailViewModel(recipe: pork).addToTonight(sessions: sessions(), context: container.mainContext) == .full)
    }

    @Test("finished sessions aren't tonight's plan")
    func finishedIgnored() throws {
        let old = CookSession(targetServeAt: nil)
        container.mainContext.insert(old)
        old.recipes = [pork]
        old.status = .finished
        #expect(!RecipeDetailViewModel(recipe: pork).isInTonight(try sessions()))
    }

    @Test("the share card renders to an image")
    func shareCard() throws {
        let image = try #require(ShareCardRenderer.uiImage(for: pork, minutes: 68))
        #expect(image.size.width >= 360)
        #expect(image.scale == 3)
    }
}
