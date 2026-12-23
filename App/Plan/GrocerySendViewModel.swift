import CookFlowCore
import Foundation
import Observation
import Shopping
import SwiftUI

extension EnvironmentValues {
    /// Where a shopping list can be sent, in button order. Store carts join this list later.
    @Entry var groceryProviders: [any GroceryProvider] = [RemindersProvider(store: EventKitReminderStore())]
}

/// Sends tonight's list to a provider and reports what happened.
@MainActor
@Observable
final class GrocerySendViewModel {
    enum Outcome: Equatable {
        case sent(String)
        /// Reminders access is off; the screen offers Share instead.
        case denied(String)
        case failed(String)
    }

    private(set) var sendingID: String?
    private(set) var outcome: Outcome?
    /// A link a store-cart provider wants opened.
    private(set) var urlToOpen: URL?

    static let listTitle = String(localized: "Tonight's shopping")

    var isSending: Bool { sendingID != nil }

    /// "Send 3 items to Reminders".
    static func buttonTitle(for provider: any GroceryProvider, count: Int) -> String {
        switch count {
        case 0: String(localized: "Send to \(provider.displayName)")
        case 1: String(localized: "Send 1 item to \(provider.displayName)")
        default: String(localized: "Send \(count) items to \(provider.displayName)")
        }
    }

    /// Providers for the send buttons; Share has its own icon.
    static func buttonProviders(_ providers: [any GroceryProvider]) -> [any GroceryProvider] {
        providers.filter { $0.id != "share" }
    }

    func send(_ items: [GroceryItem], to provider: any GroceryProvider) async {
        guard !isSending else { return }
        sendingID = provider.id
        outcome = nil
        defer { sendingID = nil }
        do {
            switch try await provider.send(items, title: Self.listTitle) {
            case .exported(let list):
                outcome = .sent(items.count == 1
                    ? String(localized: "Added 1 item to your \(list) list in \(provider.displayName).")
                    : String(localized: "Added \(items.count) items to your \(list) list in \(provider.displayName)."))
            case .openURL(let url):
                urlToOpen = url
            case .share:
                break // Share is offered through its own icon.
            }
        } catch GroceryError.accessDenied {
            outcome = .denied(GroceryError.accessDenied.errorDescription ?? "")
        } catch {
            outcome = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    func clear() {
        outcome = nil
        urlToOpen = nil
    }

    /// Plain text for the share icon.
    static func shareText(_ items: [GroceryItem]) -> String {
        ShareProvider.text(for: items, title: listTitle)
    }
}
