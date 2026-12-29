import Foundation

/// An amount in a base unit, so amounts from different recipes can be added up:
/// mass in grams, volume in millilitres, everything else counted in its own unit.
public struct Measure: Sendable, Hashable {
    public enum Dimension: Sendable, Hashable {
        case mass
        case volume
        /// A count of the given unit ("clove", "pinch"); nil for a plain count ("2 eggs").
        case count(String?)
    }

    public var dimension: Dimension
    public var amount: Double

    public init(dimension: Dimension, amount: Double) {
        self.dimension = dimension
        self.amount = amount
    }
}

/// Unit normalisation for merging ingredients (spec: Ingredient "normalised unit for
/// merging (g, ml, count)").
public enum UnitNormalizer {
    private static let aliases: [String: String] = [
        "g": "g", "gr": "g", "gram": "g", "gramme": "g",
        "kg": "kg", "kilo": "kg", "kilogram": "kg",
        "mg": "mg", "milligram": "mg",
        "oz": "oz", "ounce": "oz",
        "lb": "lb", "pound": "lb",
        "ml": "ml", "millilitre": "ml", "milliliter": "ml",
        "l": "l", "litre": "l", "liter": "l",
        "cl": "cl", "dl": "dl",
        "tsp": "tsp", "teaspoon": "tsp",
        "tbsp": "tbsp", "tbs": "tbsp", "tbl": "tbsp", "tablespoon": "tbsp",
        // Spoons in the app's other languages, so they add up as well.
        "克": "g", "公克": "g", "公斤": "kg", "千克": "kg", "毫升": "ml", "cc": "ml", "大勺": "tbsp", "大匙": "tbsp", "汤匙": "tbsp", "湯匙": "tbsp", "大さじ": "tbsp", "큰술": "tbsp", "muỗng canh": "tbsp", "cda": "tbsp", "c. à s": "tbsp", "el": "tbsp", "cucch": "tbsp", "cucchiaio": "tbsp", "cucchiai": "tbsp", "c. sopa": "tbsp",
        "小勺": "tsp", "小匙": "tsp", "茶匙": "tsp", "小さじ": "tsp", "작은술": "tsp", "muỗng cà phê": "tsp", "cdta": "tsp", "c. à c": "tsp", "tl": "tsp", "cucch.no": "tsp", "cucchiaino": "tsp", "cucchiaini": "tsp", "c. chá": "tsp",
        "cup": "cup",
        "fl oz": "fl oz", "fluid ounce": "fl oz",
    ]

    /// Grams per unit.
    private static let mass: [String: Double] = ["g": 1, "kg": 1000, "mg": 0.001, "oz": 28.35, "lb": 453.6]
    /// Millilitres per unit.
    private static let volume: [String: Double] = ["ml": 1, "l": 1000, "cl": 10, "dl": 100, "tsp": 5, "tbsp": 15, "cup": 240, "fl oz": 29.57]

    /// Units that are grams or millilitres already, or their metric multiples. Totals
    /// in these are re-expressed in g/kg or ml/l; other units are kept as typed.
    public static let metricUnits: Set<String> = ["g", "kg", "mg", "ml", "l", "cl", "dl"]

    /// One spelling per unit ("Tablespoons" → "tbsp", "cloves" → "clove"). Nil for a
    /// plain count, including a unit that just repeats the ingredient ("3 egg" eggs).
    public static func canonicalUnit(_ unit: String?, ingredient: String) -> String? {
        let raw = (unit ?? "").lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        guard !raw.isEmpty else { return nil }
        let key = nameKey(raw)
        if let known = aliases[raw] ?? aliases[key] { return known }
        let name = nameKey(ingredient)
        if key == name || name.hasSuffix(" " + key) { return nil }
        return key
    }

    /// The short spelling of a unit of weight or volume; nil if the word isn't one.
    static func knownUnit(_ word: String) -> String? {
        let raw = word.lowercased()
        return aliases[raw] ?? aliases[nameKey(raw)]
    }

    public static func measure(quantity: Double, unit: String?, ingredient: String) -> Measure {
        let canonical = canonicalUnit(unit, ingredient: ingredient)
        if let canonical, let grams = mass[canonical] { return Measure(dimension: .mass, amount: quantity * grams) }
        if let canonical, let ml = volume[canonical] { return Measure(dimension: .volume, amount: quantity * ml) }
        return Measure(dimension: .count(canonical), amount: quantity)
    }

    /// A total in the unit a cook would write: kg and l from 1000 up.
    public static func display(_ measure: Measure) -> AmountParser.Amount {
        switch measure.dimension {
        case .mass:
            measure.amount >= 1000 ? .init(quantity: tidy(measure.amount / 1000), unit: "kg") : .init(quantity: tidy(measure.amount), unit: "g")
        case .volume:
            measure.amount >= 1000 ? .init(quantity: tidy(measure.amount / 1000), unit: "l") : .init(quantity: tidy(measure.amount), unit: "ml")
        case .count(let unit):
            .init(quantity: tidy(measure.amount), unit: unit)
        }
    }

    /// Drops floating-point noise (0.30000000000000004 → 0.3).
    public static func tidy(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }

    // MARK: Names

    private static let unchanged: Set<String> = ["asparagus", "molasses", "hummus", "couscous", "rice", "swiss", "lemongrass", "series", "species", "chips"]
    private static let irregular: [String: String] = ["leaves": "leaf", "loaves": "loaf", "halves": "half", "knives": "knife"]

    /// Lower-case, single-spaced, last word singular: "Spring onions" → "spring onion".
    public static func nameKey(_ name: String) -> String {
        var words = name.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard let last = words.popLast() else { return "" }
        words.append(singular(last))
        return words.joined(separator: " ")
    }

    static func singular(_ word: String) -> String {
        if unchanged.contains(word) { return word }
        if let irregular = irregular[word] { return irregular }
        if word.hasSuffix("ss") || word.hasSuffix("us") || word.hasSuffix("is") || word.count <= 2 { return word }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("oes") { return String(word.dropLast(2)) }
        if ["ches", "shes", "sses", "xes", "zes"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        if word.hasSuffix("s") { return String(word.dropLast()) }
        return word
    }
}
