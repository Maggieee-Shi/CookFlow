import CookFlowCore

/// One line of the shopping list, as every `GroceryProvider` receives it.
public struct GroceryItem: Sendable, Hashable {
    public let name: String
    public let quantity: Double
    public let unit: String?
    public let aisle: AisleSection   // produce, meat, dairy, pantry, frozen, other

    public init(name: String, quantity: Double, unit: String?, aisle: AisleSection) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.aisle = aisle
    }

    /// "Garlic · 5 cloves", or just the name when there's no amount.
    public var displayText: String {
        let amount = AmountFormatter.format(quantity: quantity, unit: unit, scale: 1)
        return amount.isEmpty ? name : "\(name) · \(amount)"
    }
}
