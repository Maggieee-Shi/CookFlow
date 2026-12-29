import CookFlowCore

/// One ingredient from one planned recipe, already scaled to the servings being cooked.
public struct IngredientLine: Sendable, Hashable {
    public var name: String
    public var quantity: Double
    public var unit: String?
    public var aisle: AisleSection

    public init(name: String, quantity: Double, unit: String?, aisle: AisleSection) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.aisle = aisle
    }

    /// The lines for a recipe written for `recipeServings`, cooked for `servings`.
    public static func scaled(_ lines: [IngredientLine], from recipeServings: Int, to servings: Int) -> [IngredientLine] {
        guard recipeServings > 0 else { return lines }
        let factor = Double(servings) / Double(recipeServings)
        return lines.map { var line = $0; line.quantity *= factor; return line }
    }
}

extension IngredientLine {
    /// A saved recipe's ingredients for the servings being cooked. `swaps` are this meal's,
    /// by `UnitNormalizer.nameKey`; they win over what the recipe always uses instead.
    @MainActor
    public static func lines(for recipe: Recipe, servings: Int, swaps: [String: IngredientSwap] = [:]) -> [IngredientLine] {
        let lines = recipe.orderedIngredients.flatMap { ingredient -> [IngredientLine] in
            guard let swap = swaps[UnitNormalizer.nameKey(ingredient.name)] ?? ingredient.replacement.first else {
                return [IngredientLine(name: ingredient.name, quantity: ingredient.quantity, unit: ingredient.unit, aisle: ingredient.category)]
            }
            return swap.parts.map { part in
                let aisle = AisleGuesser.aisle(for: part.name)
                return IngredientLine(name: part.name, quantity: part.quantity, unit: part.unit, aisle: aisle == .other ? ingredient.category : aisle)
            }
        }
        return scaled(lines, from: recipe.servings, to: servings)
    }
}
