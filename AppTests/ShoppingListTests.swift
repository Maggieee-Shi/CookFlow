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

    private func list() throws -> ShoppingList { ShoppingList(session: session, pantry: try pantry()) }

    @Test("the list merges tonight's dishes, scaled to their servings")
    func merged() throws {
        let dishes = PlanViewModel.dishes(of: session)
        let before = try list().items
        #expect(!before.isEmpty)
        #expect(before.count <= dishes.flatMap(\.orderedIngredients).count)
        let recipe = try #require(dishes.first)
        session.setServings(recipe.servings * 2, for: recipe)
        let total = { (items: [GroceryItem]) in items.map { UnitNormalizer.measure(quantity: $0.quantity, unit: $0.unit, ingredient: $0.name).amount }.reduce(0, +) }
        #expect(total(try list().items) > total(before))
    }

    @Test("nothing is ticked at first, so nothing is sent")
    func startsUnticked() throws {
        #expect(try list().toBuy.isEmpty)
    }

    @Test("a ticked item is one to buy; unticking takes it off again")
    func tick() throws {
        let item = try #require(try list().items.first)
        try ShoppingList.setToBuy(item.name, true, session: session, context: context)
        try ShoppingList.setToBuy(item.name.uppercased(), true, session: session, context: context)
        #expect(session.itemsToBuy.count == 1)
        #expect(try list().toBuy == [item])
        try ShoppingList.setToBuy(item.name, false, session: session, context: context)
        #expect(try list().toBuy.isEmpty)
    }

    @Test("select all ticks everything but staples; clear unticks everything")
    func selectAll() throws {
        let staple = try #require(try list().items.first)
        try ShoppingList.setAlwaysHave(staple.name, true, session: session, pantry: try pantry(), context: context)
        try list().selectAll(session: session, context: context)
        let all = try list()
        #expect(all.toBuy == all.items.filter { $0.name != staple.name })
        #expect(all.stapleItems == [staple])
        try ShoppingList.clear(session: session, context: context)
        #expect(try list().toBuy.isEmpty)
    }

    @Test("a staple that ran out can be ticked, and select all keeps that tick")
    func stapleRanOut() throws {
        let staple = try #require(try list().items.first)
        try ShoppingList.setAlwaysHave(staple.name, true, session: session, pantry: try pantry(), context: context)
        try ShoppingList.setToBuy(staple.name, true, session: session, context: context)
        try list().selectAll(session: session, context: context)
        #expect(try list().toBuy.count == list().items.count)
    }

    @Test("starring unticks the item, and starring twice keeps one pantry row")
    func star() throws {
        let item = try #require(try list().items.first)
        try ShoppingList.setToBuy(item.name, true, session: session, context: context)
        try ShoppingList.setAlwaysHave(item.name, true, session: session, pantry: try pantry(), context: context)
        #expect(try list().toBuy.isEmpty)
        try ShoppingList.setAlwaysHave(item.name.uppercased(), false, session: session, pantry: try pantry(), context: context)
        #expect(try pantry().count == 1)
        #expect(try list().stapleItems.isEmpty)
    }

    @Test("each dish lists its own amounts; shared ingredients share their tick and name the other dish")
    func byDish() throws {
        let one = Recipe(title: "Dish one", servings: 2), two = Recipe(title: "Dish two", servings: 2)
        for (recipe, cloves) in [(one, 2.0), (two, 3.0)] {
            context.insert(recipe)
            recipe.ingredients = [Ingredient(order: 0, name: "Garlic", quantity: cloves, unit: "cloves", category: .produce)]
        }
        session.recipes = [one, two]
        try ShoppingList.setToBuy("garlic", true, session: session, context: context)
        let list = try list()
        #expect(list.dishes.map(\.title) == ["Dish one", "Dish two"])
        #expect(list.dishes.map { $0.items.first?.quantity } == [2, 3])
        #expect(list.dishes.allSatisfy { $0.items.allSatisfy(list.isTicked) })
        #expect(list.toBuy.map(\.quantity) == [5])
        #expect(list.otherDishes(needing: list.items[0], besides: list.dishes[0]) == ["Dish two"])
    }

    @Test("with nothing planned the list is empty")
    func nothingPlanned() {
        let list = ShoppingList(session: nil, pantry: [])
        #expect(list.items.isEmpty && list.dishes.isEmpty && list.toBuy.isEmpty)
    }
}
