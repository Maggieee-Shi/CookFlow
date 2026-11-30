import CookFlowCore
import Testing
@testable import Shopping

@Suite("Aisle guesses")
struct AisleGuesserTests {
    @Test("names map to the aisle a cook would look in", arguments: [
        ("Chicken stock", AisleSection.pantry), ("Fish sauce", .pantry), ("Pork belly", .meat), ("Eggs", .dairy),
        ("Egg noodles", .pantry), ("Coconut milk", .pantry), ("Bell peppers", .produce), ("Black pepper", .pantry),
        ("Frozen dumplings", .frozen), ("Green peas", .produce), ("Peanuts", .pantry), ("Rock sugar", .pantry), ("Kombu", .other),
    ])
    func guesses(_ name: String, _ aisle: AisleSection) {
        #expect(AisleGuesser.aisle(for: name) == aisle)
    }
}
