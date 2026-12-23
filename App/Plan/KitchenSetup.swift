import CookFlowCore
import Foundation
import Scheduler
import SwiftData

/// The user's equipment, stored as `Equipment` rows. Until they set it, a typical
/// home kitchen is assumed.
enum KitchenSetup {
    static let defaults: [EquipmentKind: Int] = [.burner: 2, .oven: 1, .riceCooker: 1, .steamer: 0, .wok: 1, .microwave: 1]
    static let countRange = 0...8

    static func counts(from equipment: [Equipment]) -> [EquipmentKind: Int] {
        var counts = defaults
        for row in equipment {
            if let kind = row.kind { counts[kind] = countRange.clamped(row.count) }
        }
        return counts
    }

    static func kitchen(from equipment: [Equipment]) -> Kitchen {
        Kitchen(equipment: counts(from: equipment))
    }

    @MainActor
    static func setCount(_ count: Int, for kind: EquipmentKind, existing: [Equipment], in context: ModelContext) {
        let value = countRange.clamped(count)
        if let row = existing.first(where: { $0.kind == kind }) {
            row.count = value
        } else {
            context.insert(Equipment(kind: kind, count: value))
        }
        try? context.save()
    }
}

extension EquipmentKind {
    var emoji: String {
        switch self {
        case .burner: "🔥"
        case .oven: "♨️"
        case .riceCooker: "🍚"
        case .steamer: "🥟"
        case .wok: "🥘"
        case .microwave: "📟"
        }
    }

    /// "Burners", "Oven" — the Kitchen sheet's row titles.
    var settingsTitle: String {
        self == .burner ? String(localized: "Burners") : displayName.prefix(1).uppercased() + displayName.dropFirst()
    }
}
