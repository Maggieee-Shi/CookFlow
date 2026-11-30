import CookFlowCore
import Testing
@testable import Shopping

private let items = IngredientMerger.sorted([
    GroceryItem(name: "Soy sauce", quantity: 3, unit: "tbsp", aisle: .pantry),
    GroceryItem(name: "Garlic", quantity: 5, unit: "clove", aisle: .produce),
    GroceryItem(name: "Pork belly", quantity: 600, unit: "g", aisle: .meat),
    GroceryItem(name: "Salt", quantity: 0, unit: nil, aisle: .pantry),
])

@Suite("Reminders provider")
struct RemindersProviderTests {
    @Test("first send asks for access, then writes one reminder per item into a CookFlow list, by aisle")
    func firstSend() async throws {
        let store = InMemoryReminderStore(access: .notDetermined, grantOnRequest: true)
        let result = try await RemindersProvider(store: store).send(items, title: "Tonight")
        #expect(result == .exported(listName: "CookFlow"))
        #expect(await store.requestCount == 1)
        let saved = await store.reminders(in: "CookFlow")
        #expect(saved.map(\.title) == ["Garlic · 5 cloves", "Pork belly · 600 g", "Salt", "Soy sauce · 3 tbsp"])
        #expect(saved.map(\.notes) == ["Produce", "Meat", "Pantry", "Pantry"])
    }

    @Test("once access is granted it isn't asked for again")
    func noSecondPrompt() async throws {
        let store = InMemoryReminderStore(access: .granted)
        _ = try await RemindersProvider(store: store).send(items, title: "Tonight")
        #expect(await store.requestCount == 0)
    }

    @Test("sending again doesn't duplicate items still open in the list")
    func noDuplicates() async throws {
        let store = InMemoryReminderStore(access: .granted)
        let provider = RemindersProvider(store: store)
        _ = try await provider.send(Array(items.prefix(2)), title: "Tonight")
        _ = try await provider.send(items, title: "Tonight")
        #expect(await store.reminders(in: "CookFlow").count == 4)
    }

    @Test("denied access throws a clear error so the screen can offer Share instead")
    func denied() async {
        let store = InMemoryReminderStore(access: .notDetermined, grantOnRequest: false)
        await #expect(throws: GroceryError.accessDenied) { try await RemindersProvider(store: store).send(items, title: "Tonight") }
        let blocked = InMemoryReminderStore(access: .denied)
        await #expect(throws: GroceryError.accessDenied) { try await RemindersProvider(store: blocked).send(items, title: "Tonight") }
        #expect(await blocked.requestCount == 0)
        #expect(await !RemindersProvider(store: blocked).isAvailable)
        #expect(GroceryError.accessDenied.errorDescription?.contains("Share") == true)
    }

    @Test("an empty list isn't sent")
    func empty() async {
        let store = InMemoryReminderStore(access: .granted)
        await #expect(throws: GroceryError.nothingToSend) { try await RemindersProvider(store: store).send([], title: "Tonight") }
    }

    @Test("identity used by the send screen")
    func identity() async {
        let provider = RemindersProvider(store: InMemoryReminderStore(access: .notDetermined))
        #expect(provider.id == "reminders")
        #expect(provider.displayName == "Reminders")
        #expect(await provider.isAvailable)
    }
}

@Suite("Share provider")
struct ShareProviderTests {
    @Test("the list becomes plain text grouped by aisle")
    func text() {
        #expect(ShareProvider.text(for: items, title: "Tonight's shopping") == """
            Tonight's shopping

            Produce
            • Garlic · 5 cloves

            Meat
            • Pork belly · 600 g

            Pantry
            • Salt
            • Soy sauce · 3 tbsp
            """)
    }

    @Test("send hands back the text for the share sheet")
    func send() async throws {
        let result = try await ShareProvider().send(items, title: "List")
        guard case .share(let text) = result else { Issue.record("expected text"); return }
        #expect(text.hasPrefix("List\n"))
        #expect(ShareProvider().id == "share")
        #expect(await ShareProvider().isAvailable)
    }
}

@Suite("Mock grocery provider")
struct MockGroceryProviderTests {
    @Test("records what was sent")
    func records() async throws {
        let mock = MockGroceryProvider()
        _ = try await mock.send(items, title: "T")
        #expect(await mock.sent == [items])
    }
}
