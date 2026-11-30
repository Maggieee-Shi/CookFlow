import CookFlowCore

/// Adds up the same ingredient across recipes: 2 + 3 cloves garlic = 5 cloves,
/// 600 g + 0.5 kg pork = 1.1 kg. Units that can't be converted stay on their own line.
public enum IngredientMerger {
    private struct Key: Hashable {
        let name: String
        let dimension: Measure.Dimension
    }

    private struct Group {
        var displayName: String
        var aisle: AisleSection
        var total: Double
        var units: Set<String?>
        var rawTotal: Double
    }

    /// Things recipes list that nobody buys.
    static let notBought: Set<String> = ["water", "cold water", "hot water", "warm water", "boiling water", "ice water", "tap water", "ice"]

    public static func merge(_ lines: [IngredientLine]) -> [GroceryItem] {
        var order: [Key] = []
        var groups: [Key: Group] = [:]
        for line in lines {
            let name = line.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !name.isEmpty, !notBought.contains(UnitNormalizer.nameKey(name)) else { continue }
            let measure = UnitNormalizer.measure(quantity: line.quantity, unit: line.unit, ingredient: name)
            let key = Key(name: UnitNormalizer.nameKey(name), dimension: measure.dimension)
            let unit = UnitNormalizer.canonicalUnit(line.unit, ingredient: name)
            if var group = groups[key] {
                group.total += measure.amount
                group.rawTotal += line.quantity
                group.units.insert(unit)
                if group.aisle == .other { group.aisle = line.aisle }
                groups[key] = group
            } else {
                order.append(key)
                groups[key] = Group(displayName: name, aisle: line.aisle, total: measure.amount, units: [unit], rawTotal: line.quantity)
            }
        }

        // "Salt to taste" (no amount) adds nothing when the same thing is measured elsewhere.
        let measuredNames = Set(order.filter { groups[$0]?.total ?? 0 > 0 }.map(\.name))
        order.removeAll { key in
            key.dimension == .count(nil) && (groups[key]?.total ?? 0) == 0 && measuredNames.contains(key.name)
        }

        let items = order.compactMap { key -> GroceryItem? in
            guard let group = groups[key] else { return nil }
            let amount = amount(for: group, dimension: key.dimension)
            let aisle = group.aisle == .other ? AisleGuesser.aisle(for: group.displayName) : group.aisle
            return GroceryItem(name: group.displayName, quantity: amount.quantity, unit: amount.unit, aisle: aisle)
        }
        return sorted(items)
    }

    /// Keeps the cook's own unit when every recipe used the same non-metric one
    /// ("3 tbsp"); otherwise grams/millilitres, shown as kg/l from 1000 up.
    private static func amount(for group: Group, dimension: Measure.Dimension) -> AmountParser.Amount {
        if group.units.count == 1, let unit = group.units.first ?? nil, !UnitNormalizer.metricUnits.contains(unit) {
            return AmountParser.Amount(quantity: UnitNormalizer.tidy(group.rawTotal), unit: unit)
        }
        return UnitNormalizer.display(Measure(dimension: dimension, amount: group.total))
    }

    /// By aisle (produce first, as a shop is walked), then name.
    public static func sorted(_ items: [GroceryItem]) -> [GroceryItem] {
        let rank = Dictionary(uniqueKeysWithValues: AisleSection.allCases.enumerated().map { ($1, $0) })
        return items.sorted {
            let (a, b) = (rank[$0.aisle] ?? 0, rank[$1.aisle] ?? 0)
            if a != b { return a < b }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}
