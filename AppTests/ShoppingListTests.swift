import CookFlowCore
import Foundation
import Shopping
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Shopping list and pantry")
struct ShoppingListTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        let recipes = SampleData.insertRecipes(into: context)
        session = CookSession(targetServeAt: nil, createdAt: now)
        context.insert(session)
        session.recipes = Array(recipes.prefix(2))
        try context.save()
    }

    private func pantry() throws -> [PantryItem] { try context.fetch(FetchDescriptor<PantryItem>()) }

    @Test("the list merges tonight's dishes, scaled to their servings")
    func merged() throws {
        let dishes = PlanViewModel.dishes(of: session)
        let list = ShoppingList(session: session, pantry: [], now: now)
        let lineCount = dishes.flatMap(\.orderedIngredients).count
        #expect(!list.toBuy.isEmpty)
        #expect(list.toBuy.count <= lineCount)
        #expect(list.atHome.isEmpty)
        let recipe = try #require(dishes.first)
        let single = ShoppingList(session: session, pantry: [], now: now).toBuy
        session.setServings(recipe.servings * 2, for: recipe)
        let doubled = ShoppingList(session: session, pantry: [], now: now).toBuy
        let total = { (items: [GroceryItem]) in items.map { UnitNormalizer.measure(quantity: $0.quantity, unit: $0.unit, ingredient: $0.name).amount }.reduce(0, +) }
        #expect(total(doubled) > total(single))
    }

    @Test("ticking an item moves it to 'at home' and the choice is saved")
    func tick() throws {
        let item = try #require(ShoppingList(session: session, pantry: [], now: now).toBuy.first)
        try ShoppingList.setAtHome(item.name, true, pantry: try pantry(), context: context, now: now)
        let saved = try pantry()
        #expect(saved.count == 1)
        let list = ShoppingList(session: session, pantry: saved, now: now)
        #expect(list.atHome.map(\.name) == [item.name])
        #expect(!list.toBuy.contains(item))
    }

    @Test("starring keeps an item ticked on future shops; unticking a staple puts it back on the list")
    func staple() throws {
        let item = try #require(ShoppingList(session: session, pantry: [], now: now).toBuy.first)
        try ShoppingList.setAlwaysHave(item.name, true, pantry: try pantry(), context: context, now: now)
        let later = now.addingTimeInterval(30 * 86_400)
        #expect(ShoppingList(session: session, pantry: try pantry(), now: later).atHome.map(\.name) == [item.name])
        #expect(ShoppingList(session: session, pantry: try pantry(), now: later).staples.contains(UnitNormalizer.nameKey(item.name)))

        try ShoppingList.setAtHome(item.name, false, pantry: try pantry(), context: context, now: later)
        let afterUntick = try pantry()
        #expect(afterUntick.first?.alwaysHave == true)
        #expect(ShoppingList(session: session, pantry: afterUntick, now: later).toBuy.contains { $0.name == item.name })
    }

    @Test("ticks are matched to the same pantry row, not duplicated")
    func noDuplicates() throws {
        let item = try #require(ShoppingList(session: session, pantry: [], now: now).toBuy.first)
        try ShoppingList.setAtHome(item.name, true, pantry: try pantry(), context: context, now: now)
        try ShoppingList.setAtHome(item.name.uppercased(), false, pantry: try pantry(), context: context, now: now)
        try ShoppingList.setAlwaysHave(item.name, true, pantry: try pantry(), context: context, now: now)
        #expect(try pantry().count == 1)
    }

    @Test("rows show the ingredient's emoji")
    func emoji() throws {
        let list = ShoppingList(session: session, pantry: [], now: now)
        let item = try #require(list.toBuy.first)
        #expect(list.emoji(for: item) != "")
    }

    @Test("with nothing planned the list is empty")
    func nothingPlanned() {
        let list = ShoppingList(session: nil, pantry: [], now: now)
        #expect(list.toBuy.isEmpty && list.atHome.isEmpty)
    }
}
