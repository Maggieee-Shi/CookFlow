import CookFlowCore
import Foundation
import Testing
@testable import Shopping

@Suite("Pantry filter")
struct PantryFilterTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let items = [
        GroceryItem(name: "Garlic", quantity: 5, unit: "clove", aisle: .produce),
        GroceryItem(name: "Pork belly", quantity: 600, unit: "g", aisle: .meat),
        GroceryItem(name: "Soy sauce", quantity: 3, unit: "tbsp", aisle: .pantry),
    ]

    @Test("with an empty pantry everything is to buy")
    func emptyPantry() {
        let split = PantryFilter.split(items, pantry: [], now: now)
        #expect(split.toBuy == items)
        #expect(split.atHome.isEmpty)
    }

    @Test("'always have' staples are pre-ticked and never expire")
    func staples() {
        let pantry = [PantryEntry(name: "soy sauce", alwaysHave: true, lastConfirmed: now.addingTimeInterval(-90 * 86_400))]
        let split = PantryFilter.split(items, pantry: pantry, now: now)
        #expect(split.atHome.map(\.name) == ["Soy sauce"])
        #expect(split.toBuy.map(\.name) == ["Garlic", "Pork belly"])
    }

    @Test("a staple unticked as missing goes on the list until it's ticked again")
    func stapleOut() {
        let pantry = [PantryEntry(name: "Soy sauce", alwaysHave: true, lastConfirmed: nil)]
        #expect(PantryFilter.split(items, pantry: pantry, now: now).toBuy.count == 3)
    }

    @Test("a one-off tick holds for a few days, then the item is asked about again")
    func oneOff() {
        let fresh = [PantryEntry(name: "Garlic", alwaysHave: false, lastConfirmed: now.addingTimeInterval(-2 * 86_400))]
        #expect(PantryFilter.split(items, pantry: fresh, now: now).atHome.map(\.name) == ["Garlic"])
        let stale = [PantryEntry(name: "Garlic", alwaysHave: false, lastConfirmed: now.addingTimeInterval(-4 * 86_400))]
        #expect(PantryFilter.split(items, pantry: stale, now: now).atHome.isEmpty)
        let never = [PantryEntry(name: "Garlic", alwaysHave: false, lastConfirmed: nil)]
        #expect(PantryFilter.split(items, pantry: never, now: now).atHome.isEmpty)
    }

    @Test("names match across plurals and case")
    func matching() {
        let pantry = [PantryEntry(name: "GARLICS", alwaysHave: true, lastConfirmed: now)]
        #expect(PantryFilter.isAtHome("garlic", pantry: pantry, now: now))
        #expect(!PantryFilter.isAtHome("ginger", pantry: pantry, now: now))
    }
}
