import CookFlowCore
import Foundation

/// The list as plain text, for the system share sheet (Messages, Notes, anything).
public struct ShareProvider: GroceryProvider {
    public let id = "share"
    public let displayName = String(localized: "Share")

    public init() {}

    public var isAvailable: Bool { get async { true } }

    public func send(_ items: [GroceryItem], title: String) async throws -> GroceryResult {
        guard !items.isEmpty else { throw GroceryError.nothingToSend }
        return .share(text: Self.text(for: items, title: title))
    }

    /// Title, then one block per aisle: "Produce\n• Garlic · 5 cloves".
    public static func text(for items: [GroceryItem], title: String) -> String {
        let sorted = IngredientMerger.sorted(items)
        var blocks = [title]
        for aisle in AisleSection.allCases {
            let lines = sorted.filter { $0.aisle == aisle }.map { "• \($0.displayText)" }
            if !lines.isEmpty { blocks.append(([aisle.displayName] + lines).joined(separator: "\n")) }
        }
        return blocks.joined(separator: "\n\n")
    }
}
