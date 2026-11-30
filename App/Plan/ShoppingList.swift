import CookFlowCore
import Foundation
import Shopping
import SwiftData

/// Tonight's merged grocery list, split by what's already at home.
@MainActor
struct ShoppingList {
    let toBuy: [GroceryItem]
    let atHome: [GroceryItem]
    /// Name keys of "always have" staples.
    let staples: Set<String>
    private let emojis: [String: String]

    init(session: CookSession?, pantry: [PantryItem], now: Date) {
        let dishes = PlanViewModel.dishes(of: session)
        var lines: [IngredientLine] = []
        var emojis: [String: String] = [:]
        for recipe in dishes {
            let servings = session?.servings(for: recipe) ?? recipe.servings
            lines += IngredientLine.lines(for: recipe, servings: servings)
            for ingredient in recipe.orderedIngredients where emojis[UnitNormalizer.nameKey(ingredient.name)] == nil {
                emojis[UnitNormalizer.nameKey(ingredient.name)] = ingredient.displayEmoji
            }
        }
        let entries = pantry.map { PantryEntry(name: $0.name, alwaysHave: $0.alwaysHave, lastConfirmed: $0.lastConfirmed) }
        let split = PantryFilter.split(IngredientMerger.merge(lines), pantry: entries, now: now)
        toBuy = split.toBuy
        atHome = split.atHome
        staples = Set(pantry.filter(\.alwaysHave).map { UnitNormalizer.nameKey($0.name) })
        self.emojis = emojis
    }

    func emoji(for item: GroceryItem) -> String {
        emojis[UnitNormalizer.nameKey(item.name)] ?? "🥄"
    }

    func isStaple(_ item: GroceryItem) -> Bool {
        staples.contains(UnitNormalizer.nameKey(item.name))
    }

    /// The items to buy in aisle order, one group per aisle.
    var toBuyByAisle: [(aisle: AisleSection, items: [GroceryItem])] {
        AisleSection.allCases.compactMap { aisle in
            let items = toBuy.filter { $0.aisle == aisle }
            return items.isEmpty ? nil : (aisle, items)
        }
    }

    // MARK: Saving choices

    /// Ticks (or unticks) an item as at home. A staple unticked stays a staple but
    /// goes on the list until it's ticked again.
    static func setAtHome(_ name: String, _ atHome: Bool, pantry: [PantryItem], context: ModelContext, now: Date = Date()) throws {
        let item = entry(named: name, in: pantry, context: context)
        item.lastConfirmed = atHome ? now : nil
        try context.save()
    }

    /// Stars (or unstars) an item as "always have". Starring also ticks it.
    static func setAlwaysHave(_ name: String, _ always: Bool, pantry: [PantryItem], context: ModelContext, now: Date = Date()) throws {
        let item = entry(named: name, in: pantry, context: context)
        item.alwaysHave = always
        if always { item.lastConfirmed = now }
        try context.save()
    }

    private static func entry(named name: String, in pantry: [PantryItem], context: ModelContext) -> PantryItem {
        let key = UnitNormalizer.nameKey(name)
        if let existing = pantry.first(where: { UnitNormalizer.nameKey($0.name) == key }) { return existing }
        let item = PantryItem(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        context.insert(item)
        return item
    }
}

extension AisleSection {
    /// Section header on the shopping list ("PRODUCE").
    var title: String { rawValue.uppercased() }
}
