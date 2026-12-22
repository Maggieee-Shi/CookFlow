import CookFlowCore
import Foundation
import Shopping
import Testing
@testable import CookFlow

private let items = [
    GroceryItem(name: "Garlic", quantity: 5, unit: "clove", aisle: .produce),
    GroceryItem(name: "Pork belly", quantity: 600, unit: "g", aisle: .meat),
]

@MainActor
@Suite("Sending the list")
struct GrocerySendViewModelTests {
    @Test("a button for every provider except Share, titled by the provider")
    func buttons() {
        let providers: [any GroceryProvider] = [
            RemindersProvider(store: InMemoryReminderStore(access: .granted)),
            ShareProvider(),
            MockGroceryProvider(id: "amazon", displayName: "Amazon"),
        ]
        let buttons = GrocerySendViewModel.buttonProviders(providers)
        #expect(buttons.map(\.id) == ["reminders", "amazon"])
        #expect(buttons.map { GrocerySendViewModel.buttonTitle(for: $0, count: 0) } == ["Send to Reminders", "Send to Amazon"])
    }

    @Test("sending to Reminders confirms how many items went where")
    func sent() async {
        let store = InMemoryReminderStore(access: .granted)
        let model = GrocerySendViewModel()
        await model.send(items, to: RemindersProvider(store: store))
        #expect(model.outcome == .sent("Added 2 items to your CookFlow list in Reminders."))
        #expect(await store.reminders(in: "CookFlow").count == 2)
        #expect(!model.isSending)
    }

    @Test("denied access says so and leaves Share as the way out")
    func denied() async {
        let model = GrocerySendViewModel()
        await model.send(items, to: RemindersProvider(store: InMemoryReminderStore(access: .denied)))
        guard case .denied(let message) = model.outcome else { Issue.record("expected denied"); return }
        #expect(message.contains("Share"))
    }

    @Test("a store cart's link is handed to the screen to open")
    func openURL() async throws {
        let url = try #require(URL(string: "https://example.com/cart"))
        let model = GrocerySendViewModel()
        await model.send(items, to: MockGroceryProvider(result: .success(.openURL(url))))
        #expect(model.urlToOpen == url)
        model.clear()
        #expect(model.urlToOpen == nil && model.outcome == nil)
    }

    @Test("other failures show their message")
    func failed() async {
        let model = GrocerySendViewModel()
        await model.send(items, to: MockGroceryProvider(result: .failure(.failed("offline"))))
        #expect(model.outcome == .failed("Couldn't send the list: offline"))
    }

    @Test("share text is the aisle-grouped list")
    func share() {
        #expect(GrocerySendViewModel.shareText(items).hasPrefix("Tonight's shopping\n\nProduce\n• Garlic · 5 cloves"))
    }
}
