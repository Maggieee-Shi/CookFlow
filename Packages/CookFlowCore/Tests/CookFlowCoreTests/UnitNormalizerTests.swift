import Testing
@testable import CookFlowCore

@Suite("Unit normalisation")
struct UnitNormalizerTests {
    @Test("unit spellings collapse to one form", arguments: [
        ("Grams", "g"), ("kilogram", "kg"), ("KG", "kg"), ("ml", "ml"), ("Litres", "l"), ("liter", "l"),
        ("tablespoons", "tbsp"), ("Tbsp.", "tbsp"), ("tsp", "tsp"), ("teaspoon", "tsp"),
        ("ounces", "oz"), ("lbs", "lb"), ("cloves", "clove"), ("Pinches", "pinch"), ("leaves", "leaf"),
    ])
    func canonical(_ input: String, _ expected: String) {
        #expect(UnitNormalizer.canonicalUnit(input, ingredient: "garlic") == expected)
    }

    @Test("no unit, or a unit that just repeats the ingredient, is a plain count")
    func countUnits() {
        #expect(UnitNormalizer.canonicalUnit(nil, ingredient: "eggs") == nil)
        #expect(UnitNormalizer.canonicalUnit("  ", ingredient: "eggs") == nil)
        #expect(UnitNormalizer.canonicalUnit("egg", ingredient: "Eggs") == nil)
        #expect(UnitNormalizer.canonicalUnit("tomatoes", ingredient: "tomato") == nil)
    }

    @Test("mass and volume convert to grams and millilitres")
    func measures() {
        #expect(UnitNormalizer.measure(quantity: 1.5, unit: "kg", ingredient: "pork") == Measure(dimension: .mass, amount: 1500))
        #expect(UnitNormalizer.measure(quantity: 2, unit: "tbsp", ingredient: "soy") == Measure(dimension: .volume, amount: 30))
        #expect(UnitNormalizer.measure(quantity: 1, unit: "l", ingredient: "stock") == Measure(dimension: .volume, amount: 1000))
        #expect(UnitNormalizer.measure(quantity: 3, unit: "cloves", ingredient: "garlic") == Measure(dimension: .count("clove"), amount: 3))
        #expect(UnitNormalizer.measure(quantity: 2, unit: nil, ingredient: "egg") == Measure(dimension: .count(nil), amount: 2))
    }

    @Test("merged totals read in a sensible unit")
    func display() {
        #expect(UnitNormalizer.display(Measure(dimension: .mass, amount: 750)) == AmountParser.Amount(quantity: 750, unit: "g"))
        #expect(UnitNormalizer.display(Measure(dimension: .mass, amount: 1250)) == AmountParser.Amount(quantity: 1.25, unit: "kg"))
        #expect(UnitNormalizer.display(Measure(dimension: .volume, amount: 45)) == AmountParser.Amount(quantity: 45, unit: "ml"))
        #expect(UnitNormalizer.display(Measure(dimension: .volume, amount: 1500)) == AmountParser.Amount(quantity: 1.5, unit: "l"))
        #expect(UnitNormalizer.display(Measure(dimension: .count("clove"), amount: 5)) == AmountParser.Amount(quantity: 5, unit: "clove"))
        #expect(UnitNormalizer.display(Measure(dimension: .count(nil), amount: 5)) == AmountParser.Amount(quantity: 5, unit: nil))
    }

    @Test("ingredient names match across plurals and case", arguments: [
        ("Tomatoes", "tomato"), ("eggs", "egg"), ("Spring onions", "spring onion"), ("berries", "berry"),
        ("  Soy   sauce ", "soy sauce"), ("asparagus", "asparagus"), ("glass noodles", "glass noodle"),
        ("peaches", "peach"), ("bay leaves", "bay leaf"), ("rice", "rice"), ("molasses", "molasses"),
    ])
    func nameKey(_ input: String, _ expected: String) {
        #expect(UnitNormalizer.nameKey(input) == expected)
    }
}
