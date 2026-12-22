import CookFlowCore
import Foundation
import Shopping
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Reminder to start cooking")
struct StartRemindersTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var startAt: Date { now.addingTimeInterval(3600) }
    var serveAt: Date { now.addingTimeInterval(8000) }

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        session = CookSession(targetServeAt: now.addingTimeInterval(8000), createdAt: now)
        context.insert(session)
        session.recipes = SampleData.insertRecipes(into: context)
        try context.save()
    }

    @Test("it goes in the CookFlow list, due when the first step starts, naming the dishes")
    func turnOn() async throws {
        let store = InMemoryReminderStore(access: .notDetermined)
        let reminders = StartReminders(store: store, notifier: RecordingStartNotifier())
        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        let saved = try #require(await store.reminders(in: "CookFlow").first)
        #expect(saved.id == session.startReminderID)
        #expect(saved.dueAt == startAt)
        #expect(saved.title.hasPrefix("Start cooking: "))
        #expect(PlanViewModel.dishes(of: session).allSatisfy { saved.title.contains($0.title) })
    }

    @Test("turning it off, or no longer needing it, deletes it")
    func turnOff() async throws {
        let store = InMemoryReminderStore(access: .granted)
        let reminders = StartReminders(store: store, notifier: RecordingStartNotifier())
        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        try await reminders.turnOff(for: session, context: context)
        #expect(await store.reminders(in: "CookFlow").isEmpty)
        #expect(session.startReminderID == nil)

        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        await reminders.sync(session, startAt: nil, serveAt: nil, context: context, now: now)
        #expect(await store.reminders(in: "CookFlow").isEmpty)
        #expect(session.startReminderID == nil)
    }

    @Test("a new dinner time moves the same reminder")
    func moves() async throws {
        let store = InMemoryReminderStore(access: .granted)
        let reminders = StartReminders(store: store, notifier: RecordingStartNotifier())
        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        let later = startAt.addingTimeInterval(1800)
        await reminders.sync(session, startAt: later, serveAt: serveAt.addingTimeInterval(1800), context: context, now: now)
        #expect(await store.reminders(in: "CookFlow").map(\.dueAt) == [later])
    }

    @Test("a reminder the cook deleted is not brought back; the switch goes off")
    func deletedByCook() async throws {
        let store = InMemoryReminderStore(access: .granted)
        let reminders = StartReminders(store: store, notifier: RecordingStartNotifier())
        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        await store.remove(id: try #require(session.startReminderID))
        await reminders.sync(session, startAt: startAt, serveAt: serveAt, context: context, now: now)
        #expect(await store.reminders(in: "CookFlow").isEmpty)
        #expect(session.startReminderID == nil)
    }

    @Test("with Reminders off it becomes a notification that also moves and cancels")
    func notification() async throws {
        let notifier = RecordingStartNotifier()
        let reminders = StartReminders(store: InMemoryReminderStore(access: .denied), notifier: notifier)
        try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        #expect(StartReminders.isNotification(session.startReminderID))
        #expect(await Array(notifier.scheduled.values) == [startAt])
        let later = startAt.addingTimeInterval(600)
        await reminders.sync(session, startAt: later, serveAt: serveAt, context: context, now: now)
        #expect(await Array(notifier.scheduled.values) == [later])
        try await reminders.turnOff(for: session, context: context)
        #expect(await notifier.scheduled.isEmpty)
    }

    @Test("with both off it says so and stays off")
    func nothingAllowed() async {
        let reminders = StartReminders(store: InMemoryReminderStore(access: .denied), notifier: RecordingStartNotifier(allowed: false))
        await #expect(throws: StartReminders.Problem.self) {
            try await reminders.turnOn(for: session, startAt: startAt, serveAt: serveAt, context: context)
        }
        #expect(session.startReminderID == nil)
    }
}
