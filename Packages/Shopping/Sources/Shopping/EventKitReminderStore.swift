import CookFlowCore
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

    public func addOne(_ draft: ReminderDraft, toList name: String) throws -> String {
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = try existingList(named: name) ?? makeList(named: name)
        Self.fill(reminder, from: draft)
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    public func update(id: String, to draft: ReminderDraft) throws -> Bool {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder, !reminder.isCompleted else { return false }
        Self.fill(reminder, from: draft)
        try store.save(reminder, commit: true)
        return true
    }

    public func remove(id: String) throws {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return }
        try store.remove(reminder, commit: true)
    }

    private static func fill(_ reminder: EKReminder, from draft: ReminderDraft) {
        reminder.title = draft.title
        reminder.notes = draft.notes
        reminder.dueDateComponents = draft.dueAt.map {
            Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0)
        }
        reminder.alarms = draft.dueAt.map { [EKAlarm(absoluteDate: $0)] }
    }

    private func existingList(named name: String) -> EKCalendar? {
        store.calendars(for: .reminder).first { $0.title == name && $0.allowsContentModifications }
    }

    private func makeList(named name: String) throws -> EKCalendar {
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = name
        guard let source = store.defaultCalendarForNewReminders()?.source
                ?? store.sources.first(where: { $0.sourceType == .calDAV || $0.sourceType == .local }) else {
            throw GroceryError.failed(String(localized: "no Reminders account on this iPhone."))
        }
        list.source = source
        try store.saveCalendar(list, commit: true)
        return list
    }
}
