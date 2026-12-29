import CookFlowCore
import Foundation
import Shopping
import SwiftData
import SwiftUI
import UserNotifications

/// Posts "time to start" when Reminders access is off. Tests use a fake.
protocol StartNotifying: Sendable {
    /// False if notifications are off too.
    func schedule(id: String, title: String, body: String, at date: Date) async -> Bool
    func cancel(id: String) async
}

/// The "start cooking" reminder: one item in the CookFlow list in Apple Reminders,
/// or a notification when Reminders access is off. Its id is saved with the meal, so
/// it can follow a changed dinner time and go away once cooking starts.
@MainActor
struct StartReminders {
    var store: any ReminderStore = EventKitReminderStore()
    var notifier: any StartNotifying = LiveStartNotifier()

    static let notificationPrefix = "cookflow.start."

    enum Problem: LocalizedError {
        case notAllowed
        var errorDescription: String? {
            String(localized: "Allow Reminders or Notifications for CookFlow in Settings to get a reminder.")
        }
    }

    static func isNotification(_ id: String?) -> Bool { id?.hasPrefix(notificationPrefix) ?? false }

    /// "Start cooking: rice, pork belly and bok choy", due when the first step starts.
    /// With `ahead`, "Start ahead: crying tiger steak", due when that has to start.
    static func draft(for session: CookSession, startAt: Date, serveAt: Date, ahead: AheadTask? = nil) -> ReminderDraft {
        if let ahead {
            return ReminderDraft(title: String(localized: "Start ahead: \(ahead.dish)"), notes: ahead.texts.joined(separator: "\n"), dueAt: ahead.startBy)
        }
        let titles = PlanViewModel.dishes(of: session).map(\.title).formatted(.list(type: .and).locale(AppLanguage.current.locale))
        return ReminderDraft(
            title: String(localized: "Start cooking: \(titles)"),
            notes: String(localized: "To eat at \(serveAt.formatted(date: .omitted, time: .shortened)). Open CookFlow and tap Start cooking."),
            dueAt: startAt
        )
    }

    func turnOn(for session: CookSession, startAt: Date, serveAt: Date, ahead: AheadTask? = nil, context: ModelContext) async throws {
        guard session.startReminderID == nil else { return }
        let draft = Self.draft(for: session, startAt: startAt, serveAt: serveAt, ahead: ahead)
        var allowed = await store.access() == .granted
        if !allowed, await store.access() == .notDetermined { allowed = (try? await store.requestAccess()) ?? false }
        if allowed {
            session.startReminderID = try await store.addOne(draft, toList: RemindersProvider.listName)
        } else {
            let id = Self.notificationPrefix + session.id.uuidString
            guard await notifier.schedule(id: id, title: String(localized: "Time to start cooking"), body: draft.title, at: ahead?.startBy ?? startAt) else { throw Problem.notAllowed }
            session.startReminderID = id
        }
        try context.save()
    }

    func turnOff(for session: CookSession, context: ModelContext) async throws {
        guard let id = session.startReminderID else { return }
        if Self.isNotification(id) { await notifier.cancel(id: id) } else { try await store.remove(id: id) }
        session.startReminderID = nil
        try context.save()
    }

    /// Moves the reminder with the plan. `startAt` nil means it is no longer needed:
    /// cooking has started, ASAP was chosen, or no dishes are left. A reminder the cook
    /// deleted or ticked off in Reminders is not brought back.
    func sync(_ session: CookSession, startAt: Date?, serveAt: Date?, ahead: AheadTask? = nil, context: ModelContext, now: Date = Date()) async {
        guard let id = session.startReminderID else { return }
        guard let startAt, let serveAt else {
            try? await turnOff(for: session, context: context)
            return
        }
        let draft = Self.draft(for: session, startAt: startAt, serveAt: serveAt, ahead: ahead)
        let due = ahead?.startBy ?? startAt
        guard due > now else { return }
        if Self.isNotification(id) {
            _ = await notifier.schedule(id: id, title: String(localized: "Time to start cooking"), body: draft.title, at: due)
        } else if await store.access() == .granted, (try? await store.update(id: id, to: draft)) == false {
            session.startReminderID = nil
            try? context.save()
        }
    }
}

struct LiveStartNotifier: StartNotifying {
    func schedule(id: String, title: String, body: String, at date: Date) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        return (try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))) != nil
    }

    func cancel(id: String) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}

/// Keeps notifications in memory, for tests and previews.
actor RecordingStartNotifier: StartNotifying {
    private let allowed: Bool
    private(set) var scheduled: [String: Date] = [:]

    init(allowed: Bool = true) { self.allowed = allowed }
    func schedule(id: String, title: String, body: String, at date: Date) -> Bool {
        if allowed { scheduled[id] = date }
        return allowed
    }
    func cancel(id: String) { scheduled[id] = nil }
}

extension EnvironmentValues {
    @Entry var startReminders: StartReminders = MainActor.assumeIsolated { StartReminders() }
}

/// Watches tonight's plan from the root view, so the reminder follows changes made on
/// any tab.
struct StartReminderSync: ViewModifier {
    @Query private var sessions: [CookSession]
    @Query private var equipment: [Equipment]
    @Environment(\.modelContext) private var context
    @Environment(\.startReminders) private var reminders

    /// Everything that can move the start time.
    private struct Key: Equatable {
        struct Meal: Equatable {
            let id: UUID, reminder: String, target: Date?, status: String
            let dishes: [String]
            let ahead: [String]
        }
        let meals: [Meal]
        let kitchen: [String]
    }

    func body(content: Content) -> some View {
        content.task(id: key) {
            for session in sessions where session.startReminderID != nil {
                let preview = Self.preview(session, equipment: equipment)
                let ahead = preview.flatMap { AheadPlan.next(for: session, cookingStartsAt: $0.startAt, now: Date()) }
                await reminders.sync(session, startAt: preview?.startAt, serveAt: preview?.serveAt, ahead: ahead, context: context)
            }
        }
    }

    private var key: Key {
        Key(
            meals: sessions.filter { $0.startReminderID != nil }.map { session in
                Key.Meal(
                    id: session.id, reminder: session.startReminderID ?? "", target: session.targetServeAt, status: session.statusRaw,
                    dishes: PlanViewModel.dishes(of: session).map { recipe in
                        recipe.title + recipe.orderedSteps.map { "|\($0.durationMin),\($0.activeMin)\($0.isAhead ? "a" : "")" }.joined()
                    },
                    ahead: session.aheadChoices.map { "\($0.stepID)\($0.decision)" }.sorted()
                )
            },
            kitchen: equipment.map { "\($0.kindRaw)\($0.count)" }.sorted()
        )
    }

    private static func preview(_ session: CookSession, equipment: [Equipment]) -> TimelinePreview? {
        let dishes = PlanViewModel.dishes(of: session)
        guard session.status == .planned, let target = session.targetServeAt, !dishes.isEmpty else { return nil }
        return try? TimelinePlanner.preview(recipes: dishes, kitchen: KitchenSetup.kitchen(from: equipment), serveAt: target, now: Date(), ahead: session.aheadDecisions)
    }
}
