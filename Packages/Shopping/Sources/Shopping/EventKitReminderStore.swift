import EventKit
import Foundation

/// Apple Reminders through EventKit.
public actor EventKitReminderStore: ReminderStore {
    private let store = EKEventStore()

    public init() {}

    public func access() -> ReminderAccess {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .notDetermined: .notDetermined
        case .fullAccess: .granted
        default: .denied
        }
    }

    public func requestAccess() async throws -> Bool {
        try await store.requestFullAccessToReminders()
    }

    public func openTitles(inList name: String) async throws -> [String] {
        guard let list = existingList(named: name) else { return [] }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).compactMap(\.title))
            }
        }
    }

    public func add(_ reminders: [ReminderDraft], toList name: String) throws {
        let list = try existingList(named: name) ?? makeList(named: name)
        for draft in reminders {
            let reminder = EKReminder(eventStore: store)
            reminder.title = draft.title
            reminder.notes = draft.notes
            reminder.calendar = list
            try store.save(reminder, commit: false)
        }
        try store.commit()
    }

    private func existingList(named name: String) -> EKCalendar? {
        store.calendars(for: .reminder).first { $0.title == name && $0.allowsContentModifications }
    }

    private func makeList(named name: String) throws -> EKCalendar {
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = name
        guard let source = store.defaultCalendarForNewReminders()?.source
                ?? store.sources.first(where: { $0.sourceType == .calDAV || $0.sourceType == .local }) else {
            throw GroceryError.failed("no Reminders account on this iPhone.")
        }
        list.source = source
        try store.saveCalendar(list, commit: true)
        return list
    }
}
