import CookFlowCore
import Testing
@testable import Shopping

private func line(_ name: String, _ quantity: Double, _ unit: String?, _ aisle: AisleSection = .other) -> IngredientLine {
    IngredientLine(name: name, quantity: quantity, unit: unit, aisle: aisle)
}

@Suite("Ingredient merge")
struct IngredientMergerTests {
    @Test("the same ingredient in two recipes is added up (2 + 3 cloves garlic = 5 cloves)")
    func sameUnit() {
        let items = IngredientMerger.merge([line("Garlic", 2, "cloves", .produce), line("garlic", 3, "clove", .produce)])
        #expect(items == [GroceryItem(name: "Garlic", quantity: 5, unit: "clove", aisle: .produce)])
    }

    @Test("grams and kilograms merge, shown in kg once it passes 1 kg")
    func mass() {
        let items = IngredientMerger.merge([line("Pork belly", 600, "g", .meat), line("pork belly", 0.5, "kg", .meat)])
        #expect(items == [GroceryItem(name: "Pork belly", quantity: 1.1, unit: "kg", aisle: .meat)])
    }

    @Test("ml and litres merge")
    func volume() {
        let items = IngredientMerger.merge([line("Chicken stock", 500, "ml", .pantry), line("Chicken stock", 1, "l", .pantry)])
        #expect(items == [GroceryItem(name: "Chicken stock", quantity: 1.5, unit: "l", aisle: .pantry)])
    }

    @Test("spoons stay in spoons when every recipe uses the same one")
    func spoonsKept() {
        let items = IngredientMerger.merge([line("Soy sauce", 2, "tbsp", .pantry), line("soy sauce", 1, "Tbsp", .pantry)])
        #expect(items == [GroceryItem(name: "Soy sauce", quantity: 3, unit: "tbsp", aisle: .pantry)])
    }

    @Test("mixed volume units fall back to millilitres")
    func mixedVolume() {
        let items = IngredientMerger.merge([line("Soy sauce", 2, "tbsp", .pantry), line("Soy sauce", 1, "tsp", .pantry)])
        #expect(items == [GroceryItem(name: "Soy sauce", quantity: 35, unit: "ml", aisle: .pantry)])
    }

    @Test("counts merge across plural names and units that repeat the name")
    func counts() {
        let items = IngredientMerger.merge([line("Eggs", 3, "egg", .dairy), line("egg", 2, nil, .dairy)])
        #expect(items == [GroceryItem(name: "Eggs", quantity: 5, unit: nil, aisle: .dairy)])
    }

    @Test("units that can't be converted are kept as separate lines")
    func unknownUnitsSeparate() {
        let items = IngredientMerger.merge([line("Salt", 1, "pinch", .pantry), line("Salt", 5, "g", .pantry), line("Salt", 2, "pinches", .pantry)])
        #expect(items.count == 2)
        #expect(items.contains(GroceryItem(name: "Salt", quantity: 3, unit: "pinch", aisle: .pantry)))
        #expect(items.contains(GroceryItem(name: "Salt", quantity: 5, unit: "g", aisle: .pantry)))
    }

    @Test("mass and volume of the same thing stay apart")
    func massVersusVolume() {
        let items = IngredientMerger.merge([line("Sugar", 30, "g", .pantry), line("Sugar", 1, "tbsp", .pantry)])
        #expect(items.count == 2)
    }

    @Test("an amount-less line ('salt to taste') joins a measured one without changing it")
    func toTaste() {
        let items = IngredientMerger.merge([line("Salt", 0, nil, .pantry), line("Salt", 0, nil, .pantry)])
        #expect(items == [GroceryItem(name: "Salt", quantity: 0, unit: nil, aisle: .pantry)])
        let joined = IngredientMerger.merge([line("Salt", 0, nil, .pantry), line("Salt", 5, "g", .pantry)])
        #expect(joined == [GroceryItem(name: "Salt", quantity: 5, unit: "g", aisle: .pantry)])
    }

    @Test("every item gets an aisle: the recipe's, or a guess from the name")
    func aisles() {
        let items = IngredientMerger.merge([
            line("Tofu", 400, "g"), line("Scallions", 2, nil), line("Chicken thighs", 500, "g"),
            line("Frozen peas", 100, "g"), line("Milk", 200, "ml"), line("Doubanjiang", 1, "tbsp"), line("Mystery", 1, nil),
        ])
        let aisle = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.aisle) })
        #expect(aisle["Tofu"] == .produce)
        #expect(aisle["Scallions"] == .produce)
        #expect(aisle["Chicken thighs"] == .meat)
        #expect(aisle["Frozen peas"] == .frozen)
        #expect(aisle["Milk"] == .dairy)
        #expect(aisle["Doubanjiang"] == .pantry)
        #expect(aisle["Mystery"] == .other)
    }

    @Test("a known aisle wins over 'other' when recipes disagree")
    func aisleConflict() {
        let items = IngredientMerger.merge([line("Ginger", 1, "piece", .other), line("Ginger", 2, "piece", .produce)])
        #expect(items.first?.aisle == .produce)
    }

    @Test("the list is ordered by aisle, then name")
    func order() {
        let items = IngredientMerger.merge([
            line("Soy sauce", 1, "tbsp", .pantry), line("Pork", 300, "g", .meat),
            line("Onion", 1, nil, .produce), line("Carrot", 1, nil, .produce),
        ])
        #expect(items.map(\.name) == ["Carrot", "Onion", "Pork", "Soy sauce"])
    }

    @Test("lines are scaled to the servings being cooked")
    func scaling() {
        let lines = IngredientLine.scaled([line("Rice", 300, "g", .pantry)], from: 2, to: 4)
        #expect(lines.first?.quantity == 600)
        #expect(IngredientLine.scaled([line("Rice", 300, "g")], from: 0, to: 4).first?.quantity == 300)
    }

    @Test("blank names and tap water are dropped")
    func blanks() {
        #expect(IngredientMerger.merge([line("  ", 2, "g"), line("Water", 450, "ml"), line("Boiling water", 1, "l")]).isEmpty)
        #expect(IngredientMerger.merge([line("Coconut water", 200, "ml")]).count == 1)
    }
}
