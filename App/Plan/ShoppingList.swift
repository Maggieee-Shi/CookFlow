import CookFlowCore
import Foundation
import Shopping
import SwiftData

/// Everything tonight's dishes need, in total and dish by dish, with what the cook
/// ticked to buy. Ticks belong to the ingredient, so garlic ticked under one dish is
/// ticked under all of them.
@MainActor
struct ShoppingList {
    /// One dish's own ingredients, scaled to its servings.
    struct Dish: Identifiable {
        let id: UUID
        let title: String
        let emoji: String
        let items: [GroceryItem]
    }

    /// Merged across dishes, in aisle order.
    let items: [GroceryItem]
    let dishes: [Dish]
    /// Name keys of "always have" staples.
    let staples: Set<String>
    /// Name keys ticked to buy.
    let ticked: Set<String>
    private let emojis: [String: String]

    init(session: CookSession?, pantry: [PantryItem]) {
        var lines: [IngredientLine] = []
        var emojis: [String: String] = [:]
        var dishes: [Dish] = []
        for recipe in PlanViewModel.dishes(of: session) {
            let own = IngredientLine.lines(for: recipe, servings: session?.servings(for: recipe) ?? recipe.servings)
            lines += own
            dishes.append(Dish(id: recipe.id, title: recipe.title, emoji: recipe.emoji, items: IngredientMerger.merge(own)))
            for ingredient in recipe.orderedIngredients where emojis[Self.key(ingredient.name)] == nil {
                emojis[Self.key(ingredient.name)] = ingredient.displayEmoji
            }
        }
        items = IngredientMerger.merge(lines)
        self.dishes = dishes
        staples = Set(pantry.filter(\.alwaysHave).map { Self.key($0.name) })
        ticked = Set(session?.itemsToBuy ?? [])
        self.emojis = emojis
    }

    private static func key(_ name: String) -> String { UnitNormalizer.nameKey(name) }

    func emoji(for item: GroceryItem) -> String { emojis[Self.key(item.name)] ?? "🥄" }
    func isStaple(_ item: GroceryItem) -> Bool { staples.contains(Self.key(item.name)) }
    func isTicked(_ item: GroceryItem) -> Bool { ticked.contains(Self.key(item.name)) }

    /// What gets sent: the ticked items, with amounts for all dishes together.
    var toBuy: [GroceryItem] { items.filter(isTicked) }

    /// Staples tonight's dishes use. Ticked only when one has run out.
    var stapleItems: [GroceryItem] { items.filter(isStaple) }

    /// Everything but staples in aisle order, one group per aisle.
    var byAisle: [(aisle: AisleSection, items: [GroceryItem])] {
        AisleSection.allCases.compactMap { aisle in
            let group = items.filter { $0.aisle == aisle && !isStaple($0) }
            return group.isEmpty ? nil : (aisle, group)
        }
    }

    /// The other dishes that need this ingredient too.
    func otherDishes(needing item: GroceryItem, besides dish: Dish) -> [String] {
        dishes.filter { other in
            other.id != dish.id && other.items.contains { Self.key($0.name) == Self.key(item.name) }
        }.map(\.title)
    }

    // MARK: Saving choices

    static func setToBuy(_ name: String, _ buy: Bool, session: CookSession, context: ModelContext) throws {
        session.itemsToBuy.removeAll { $0 == key(name) }
        if buy { session.itemsToBuy.append(key(name)) }
        try context.save()
    }

    /// Ticks everything except staples, which are at home unless ticked one by one.
    func selectAll(session: CookSession, context: ModelContext) throws {
        let keys = ticked.union(items.filter { !isStaple($0) }.map { Self.key($0.name) })
        session.itemsToBuy = keys.sorted()
        try context.save()
    }

    static func clear(session: CookSession, context: ModelContext) throws {
        session.itemsToBuy = []
        try context.save()
    }

    /// Stars (or unstars) an ingredient as "always have". Starring also unticks it.
    static func setAlwaysHave(_ name: String, _ always: Bool, session: CookSession?, pantry: [PantryItem], context: ModelContext) throws {
        if let existing = pantry.first(where: { key($0.name) == key(name) }) {
            existing.alwaysHave = always
        } else {
            let item = PantryItem(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
            item.alwaysHave = always
            context.insert(item)
        }
        if always { session?.itemsToBuy.removeAll { $0 == key(name) } }
        try context.save()
    }
}

extension AisleSection {
    /// Section header on the shopping list ("PRODUCE").
    var title: String {
        switch self {
        case .produce: String(localized: "PRODUCE")
        case .meat: String(localized: "MEAT")
        case .dairy: String(localized: "DAIRY")
        case .pantry: String(localized: "PANTRY")
        case .frozen: String(localized: "FROZEN")
        case .other: String(localized: "OTHER")
        }
    }
}
