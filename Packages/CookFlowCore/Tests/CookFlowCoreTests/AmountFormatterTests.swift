import SwiftData
import Testing
@testable import CookFlowCore

@Suite("Amount formatting")
struct AmountFormatterTests {
    @Test("metric weights and volumes round to whole numbers", arguments: [
        (600.0, "g", 1.0, "600 g"), (600.0, "g", 0.5, "300 g"), (450.0, "ml", 1.5, "675 ml"), (333.3, "g", 1.0, "333 g"),
    ])
    func metric(q: Double, unit: String, scale: Double, expected: String) {
        #expect(AmountFormatter.format(quantity: q, unit: unit, scale: scale) == expected)
    }

    @Test("small metric amounts keep one decimal", arguments: [(2.5, "g", "2.5 g"), (1.0, "l", "1 l"), (0.75, "kg", "0.8 kg")])
    func smallMetric(q: Double, unit: String, expected: String) {
        #expect(AmountFormatter.format(quantity: q, unit: unit, scale: 1) == expected)
    }

    @Test("spoons, cups and counts use kitchen fractions", arguments: [
        (3.0, "tbsp", 0.5, "1½ tbsp"), (1.0, "tbsp", 0.25, "¼ tbsp"), (1.0, "cup", 1.0 / 3.0, "⅓ cup"),
        (2.0, nil as String?, 1.5, "3"), (1.0, nil as String?, 0.5, "½"), (3.0, "tsp", 0.25, "¾ tsp"),
    ])
    func fractions(q: Double, unit: String?, scale: Double, expected: String) {
        #expect(AmountFormatter.format(quantity: q, unit: unit, scale: scale) == expected)
    }

    @Test("count-like units are pluralised", arguments: [
        (3.0, "clove", 1.0, "3 cloves"), (1.0, "clove", 1.0, "1 clove"), (3.0, "slice", 0.5, "1½ slices"), (2.0, "piece", 1.0, "2 pieces"),
    ])
    func plurals(q: Double, unit: String, scale: Double, expected: String) {
        #expect(AmountFormatter.format(quantity: q, unit: unit, scale: scale) == expected)
    }

    @Test("a tiny scaled amount never shows as zero")
    func neverZero() {
        #expect(AmountFormatter.format(quantity: 1, unit: "tsp", scale: 0.05) == "¼ tsp")
        #expect(AmountFormatter.format(quantity: 1, unit: "g", scale: 0.01) == "0.1 g")
    }

    @Test("no quantity shows the unit alone, or nothing")
    func noQuantity() {
        #expect(AmountFormatter.format(quantity: 0, unit: "pinch", scale: 1) == "pinch")
        #expect(AmountFormatter.format(quantity: 0, unit: nil, scale: 1) == "")
    }

    @Test("equipment has readable names")
    func equipmentNames() {
        #expect(EquipmentKind.riceCooker.displayName == "rice cooker")
        #expect(EquipmentKind.allCases.allSatisfy { !$0.displayName.isEmpty })
    }
}

@MainActor
@Suite("Ingredient emoji")
struct IngredientEmojiTests {
    @Test("an ingredient shows its emoji, or a spoon when it has none")
    func displayEmoji() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let garlic = Ingredient(order: 0, name: "Garlic", emoji: "🧄", quantity: 3, unit: "clove", category: .produce)
        let mystery = Ingredient(order: 1, name: "Mystery", quantity: 1, unit: nil, category: .other)
        container.mainContext.insert(garlic)
        container.mainContext.insert(mystery)
        #expect(garlic.displayEmoji == "🧄")
        #expect(mystery.displayEmoji == "🥄")
    }
}
