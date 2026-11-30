import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Recipe → scheduler")
struct RecipeSchedulingTests {
    let container: ModelContainer
    let recipes: [Recipe]

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        recipes = SampleData.insertRecipes(into: container.mainContext)
    }

    private func recipe(_ title: String) throws -> Recipe {
        try #require(recipes.first { $0.title == title })
    }

    @Test("sample dishes take the time the Figma cards show", arguments: [
        ("Steamed jasmine rice", 45), ("Red-braised pork belly", 68), ("Garlic bok choy stir-fry", 15),
    ])
    func totalMinutes(title: String, minutes: Int) throws {
        #expect(try recipe(title).totalMinutes() == minutes)
    }

    @Test("steps keep their ids, the recipe id as dish, timing, equipment and dependencies")
    func mapping() throws {
        let pork = try recipe("Red-braised pork belly")
        let steps = pork.schedulerSteps()
        let ordered = pork.orderedSteps
        #expect(steps.map(\.id) == ordered.map(\.id))
        #expect(steps.allSatisfy { $0.dishID == pork.id })
        #expect(steps[1].durationMin == 8)
        #expect(steps[1].activeMin == 8)
        #expect(steps[1].equipment == .burner)
        #expect(steps[1].dependsOn == [ordered[0].id])
        #expect(steps[2].canHoldMin == 20)
    }

    @Test("a recipe with no steps has no total time")
    func noSteps() {
        let empty = Recipe(title: "Toast")
        container.mainContext.insert(empty)
        #expect(empty.totalMinutes() == nil)
    }

    @Test("steps the scheduler rejects give no total time")
    func invalidSteps() {
        let looped = Recipe(title: "Loop")
        container.mainContext.insert(looped)
        let a = Step(order: 0, text: "A", durationMin: 5), b = Step(order: 1, text: "B", durationMin: 5)
        looped.steps = [a, b]
        a.dependsOn = [b]
        b.dependsOn = [a]
        #expect(looped.totalMinutes() == nil)
    }

    @Test("the scheduler is injectable")
    func usesGivenScheduler() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let fixed = MockScheduler(result: .success(Plan(steps: [], startAt: start, serveAt: start.addingTimeInterval(600))))
        #expect(try recipe("Steamed jasmine rice").totalMinutes(using: fixed) == 10)
    }
}
