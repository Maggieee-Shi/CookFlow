import CookFlowCore
import Foundation

/// What the pantry knows about one ingredient: a copy of a `PantryItem`.
public struct PantryEntry: Sendable, Hashable {
    public var name: String
    public var alwaysHave: Bool
    public var lastConfirmed: Date?

    public init(name: String, alwaysHave: Bool, lastConfirmed: Date?) {
        self.name = name
        self.alwaysHave = alwaysHave
        self.lastConfirmed = lastConfirmed
    }
}

/// Splits the merged list into what to buy and what's already at home.
///
/// - A staple ("always have") is at home until the cook unticks it as missing
///   (`lastConfirmed` cleared), and stays at home once ticked again.
/// - Anything else ticked "at home" stays ticked for `oneOffLifetime`, long enough
///   for one shop, then is asked about again.
public enum PantryFilter {
    public static let oneOffLifetime: TimeInterval = 3 * 86_400

    public struct Split: Sendable, Hashable {
        public var toBuy: [GroceryItem]
        public var atHome: [GroceryItem]
    }

    public static func split(_ items: [GroceryItem], pantry: [PantryEntry], now: Date) -> Split {
        let index = byName(pantry)
        var split = Split(toBuy: [], atHome: [])
        for item in items {
            if isAtHome(index[UnitNormalizer.nameKey(item.name)], now: now) {
                split.atHome.append(item)
            } else {
                split.toBuy.append(item)
            }
        }
        return split
    }

    public static func isAtHome(_ name: String, pantry: [PantryEntry], now: Date) -> Bool {
        isAtHome(byName(pantry)[UnitNormalizer.nameKey(name)], now: now)
    }

    static func isAtHome(_ entry: PantryEntry?, now: Date) -> Bool {
        guard let entry, let confirmed = entry.lastConfirmed else { return false }
        return entry.alwaysHave || now.timeIntervalSince(confirmed) <= oneOffLifetime
    }

    private static func byName(_ pantry: [PantryEntry]) -> [String: PantryEntry] {
        Dictionary(pantry.map { (UnitNormalizer.nameKey($0.name), $0) }) { first, second in
            (second.lastConfirmed ?? .distantPast) > (first.lastConfirmed ?? .distantPast) ? second : first
        }
    }
}
