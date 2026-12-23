import CookFlowCore
import Foundation

/// What happened when a list was sent.
public enum GroceryResult: Sendable, Equatable {
    case exported(listName: String)  // e.g. Reminders
    case openURL(URL)                // future store carts
    case share(text: String)         // plain text for the share sheet
}

public enum GroceryError: LocalizedError, Equatable, Sendable {
    case accessDenied
    case nothingToSend
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .accessDenied: String(localized: "CookFlow can't add to Reminders. Allow it in Settings › Privacy › Reminders, or use Share to send the list.")
        case .nothingToSend: String(localized: "Everything's already at home, so there's nothing to send.")
        case .failed(let reason): String(localized: "Couldn't send the list: \(reason)")
        }
    }
}

/// A place a shopping list can go. Store carts (Instacart, Amazon) are added later
/// as new conforming types; callers don't change.
public protocol GroceryProvider: Sendable {
    var id: String { get }           // "reminders", "share", later "instacart" or "amazon"
    var displayName: String { get }
    var isAvailable: Bool { get async }
    func send(_ items: [GroceryItem], title: String) async throws -> GroceryResult
}

extension AisleSection {
    /// "Produce", "Meat"… for list headings and reminder notes.
    public var displayName: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// For previews and tests: records what it was asked to send.
public actor MockGroceryProvider: GroceryProvider {
    public nonisolated let id: String
    public nonisolated let displayName: String
    private let result: Result<GroceryResult, GroceryError>
    private let available: Bool
    public private(set) var sent: [[GroceryItem]] = []

    public init(id: String = "mock", displayName: String = "Mock list", available: Bool = true,
                result: Result<GroceryResult, GroceryError> = .success(.exported(listName: "Mock"))) {
        self.id = id
        self.displayName = displayName
        self.available = available
        self.result = result
    }

    public var isAvailable: Bool { available }

    public func send(_ items: [GroceryItem], title: String) async throws -> GroceryResult {
        sent.append(items)
        return try result.get()
    }
}
