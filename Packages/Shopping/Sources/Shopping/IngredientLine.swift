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
    /// A saved recipe's ingredients for the servings being cooked.
    @MainActor
    public static func lines(for recipe: Recipe, servings: Int) -> [IngredientLine] {
        let lines = recipe.orderedIngredients.map {
            IngredientLine(name: $0.name, quantity: $0.quantity, unit: $0.unit, aisle: $0.category)
        }
        return scaled(lines, from: recipe.servings, to: servings)
    }
}
