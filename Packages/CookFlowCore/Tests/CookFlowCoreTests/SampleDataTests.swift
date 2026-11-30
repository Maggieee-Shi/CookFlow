import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

@MainActor
@Suite("Sample data")
struct SampleDataTests {
    @Test("seeding an empty store inserts the three sample recipes with steps and ingredients")
    func seedsEmptyStore() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext

        #expect(try SampleData.seedIfEmpty(context) == 3)

        let recipes = try context.fetch(FetchDescriptor<Recipe>(sortBy: [SortDescriptor(\.title)]))
        #expect(recipes.map(\.title) == ["Garlic bok choy stir-fry", "Red-braised pork belly", "Steamed jasmine rice"])
        for recipe in recipes {
            #expect(!recipe.orderedIngredients.isEmpty)
            let steps = recipe.orderedSteps
            #expect(steps.count >= 2)
            // Each step after the first depends on the one before; the last can wait a while.
            for (earlier, later) in zip(steps, steps.dropFirst()) {
                #expect(later.dependsOn?.map(\.id) == [earlier.id])
            }
            #expect(steps.allSatisfy { $0.activeMin <= $0.durationMin })
            #expect(recipe.emoji != RecipeCover.fallbackEmoji, "\(recipe.title) has its own emoji")
        }
    }

    @Test("seeding a store that already has recipes does nothing")
    func leavesExistingStoreAlone() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        context.insert(Recipe(title: "Mine"))
        try context.save()

        #expect(try SampleData.seedIfEmpty(context) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Recipe>()) == 1)
    }
}
