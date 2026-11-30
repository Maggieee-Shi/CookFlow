import CookFlowCore
import Foundation

public enum ReminderAccess: Sendable, Equatable {
    case notDetermined, granted, denied
}

/// One reminder to add.
public struct ReminderDraft: Sendable, Equatable {
    public var title: String
    public var notes: String?

    public init(title: String, notes: String?) {
        self.title = title
        self.notes = notes
    }
}

/// The parts of Reminders that `RemindersProvider` uses. `EventKitReminderStore` is
/// the real one; `InMemoryReminderStore` is for tests and previews.
public protocol ReminderStore: Sendable {
    func access() async -> ReminderAccess
    /// Shows the system prompt. True if the user allowed access.
    func requestAccess() async throws -> Bool
    /// Titles of reminders not yet done in the named list; empty if there's no such list.
    func openTitles(inList name: String) async throws -> [String]
    /// Adds reminders in order, creating the list if needed.
    func add(_ reminders: [ReminderDraft], toList name: String) async throws
}

/// Writes one reminder per item into a "CookFlow" list, ordered by aisle, with the
/// aisle in the notes. Asks for Reminders access only when first used.
public struct RemindersProvider: GroceryProvider {
    public static let listName = "CookFlow"
    public let id = "reminders"
    public let displayName = "Reminders"
    private let store: any ReminderStore

    public init(store: any ReminderStore) {
        self.store = store
    }

    public var isAvailable: Bool {
        get async { await store.access() != .denied }
    }

    public func send(_ items: [GroceryItem], title: String) async throws -> GroceryResult {
        guard !items.isEmpty else { throw GroceryError.nothingToSend }
        switch await store.access() {
        case .denied:
            throw GroceryError.accessDenied
        case .notDetermined:
            guard try await store.requestAccess() else { throw GroceryError.accessDenied }
        case .granted:
            break
        }
        // Items still open from an earlier send aren't added twice.
        let open = Set(try await store.openTitles(inList: Self.listName).map(Self.itemKey))
        let drafts = IngredientMerger.sorted(items)
            .filter { !open.contains(Self.itemKey($0.displayText)) }
            .map { ReminderDraft(title: $0.displayText, notes: $0.aisle.displayName) }
        if !drafts.isEmpty { try await store.add(drafts, toList: Self.listName) }
        return .exported(listName: Self.listName)
    }

    /// The ingredient part of a reminder title, so "Garlic · 3 cloves" matches "garlic".
    static func itemKey(_ title: String) -> String {
        let name = title.components(separatedBy: " · ").first ?? title
        return UnitNormalizer.nameKey(name)
    }
}

/// Reminders kept in memory: the fake store for tests and previews.
public actor InMemoryReminderStore: ReminderStore {
    public struct Saved: Sendable, Equatable {
        public var title: String
        public var notes: String?
        public var isCompleted: Bool
    }

    private var status: ReminderAccess
    private let grantOnRequest: Bool
    private var lists: [String: [Saved]] = [:]
    public private(set) var requestCount = 0

    public init(access: ReminderAccess, grantOnRequest: Bool = true) {
        self.status = access
        self.grantOnRequest = grantOnRequest
    }

    public func access() -> ReminderAccess { status }

    public func requestAccess() -> Bool {
        requestCount += 1
        status = grantOnRequest ? .granted : .denied
        return grantOnRequest
    }

    public func openTitles(inList name: String) -> [String] {
        (lists[name] ?? []).filter { !$0.isCompleted }.map(\.title)
    }

    public func add(_ reminders: [ReminderDraft], toList name: String) {
        lists[name, default: []] += reminders.map { Saved(title: $0.title, notes: $0.notes, isCompleted: false) }
    }

    public func reminders(in name: String) -> [Saved] { lists[name] ?? [] }
}
