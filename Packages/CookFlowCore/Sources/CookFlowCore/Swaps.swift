import Foundation

/// Something to use instead of a missing ingredient: "½ tbsp lime juice + ½ tbsp brown sugar".
public struct IngredientSwap: Codable, Sendable, Hashable {
    public struct Part: Codable, Sendable, Hashable {
        public var name: String
        public var quantity: Double
        public var unit: String?

        public init(_ name: String, _ quantity: Double, _ unit: String? = nil) {
            self.name = name
            self.quantity = quantity
            self.unit = unit
        }
    }

    /// Amounts are for the whole ingredient at the recipe's own servings. Empty means "leave it out".
    public var parts: [Part]
    /// How the dish changes: "Sharper, less fruity".
    public var effect: String
    /// Suggested by the on-device model, so not checked.
    public var isAI: Bool

    public init(parts: [Part], effect: String = "", isAI: Bool = false) {
        self.parts = parts
        self.effect = effect
        self.isAI = isAI
    }

    /// Something the cook typed: "1 tbsp lime juice", or just "lime juice" for the same
    /// amount as the ingredient it replaces. Nil for blank text.
    public init?(typed text: String, quantity: Double, unit: String?) {
        let parts = text.split(separator: "+").compactMap { piece -> Part? in
            let own = PlainTextRecipeParser.ingredient(piece.trimmingCharacters(in: .whitespaces))
            guard !own.name.isEmpty else { return nil }
            return own.quantity > 0 ? Part(own.name, own.quantity, own.unit) : Part(own.name, quantity, unit)
        }
        guard !parts.isEmpty else { return nil }
        self.init(parts: parts)
    }

    public var isLeaveOut: Bool { parts.isEmpty }

    /// "½ tbsp lime juice + ½ tbsp brown sugar", for the servings chosen.
    public func text(scale: Double = 1) -> String {
        parts.map { part in
            let amount = AmountFormatter.format(quantity: part.quantity, unit: part.unit, scale: scale)
            return amount.isEmpty ? part.name : "\(amount) \(part.name)"
        }.joined(separator: " + ")
    }

    /// "lime juice + brown sugar".
    public var names: String { parts.map(\.name).joined(separator: " + ") }
}

/// A swap for one meal, so the saved recipe stays as it was.
public struct MealSwap: Codable, Sendable, Hashable {
    public var recipeID: UUID
    /// `UnitNormalizer.nameKey` of the ingredient; ingredients have no lasting id.
    public var ingredientKey: String
    public var swap: IngredientSwap

    public init(recipeID: UUID, ingredientKey: String, swap: IngredientSwap) {
        self.recipeID = recipeID
        self.ingredientKey = ingredientKey
        self.swap = swap
    }
}

/// What the cook decided about a step that should be done ahead.
public struct AheadChoice: Codable, Sendable, Hashable {
    public enum Decision: String, Codable, Sendable { case done, quick }
    public var stepID: UUID
    public var decision: Decision

    public init(stepID: UUID, decision: Decision) {
        self.stepID = stepID
        self.decision = decision
    }
}
