import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Live Activity and step timers")
struct CookingAlertsTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        let recipes = SampleData.insertRecipes(into: context)
        session = CookSession(targetServeAt: nil, createdAt: start)
        context.insert(session)
        session.recipes = recipes
        let preview = try TimelinePlanner.preview(recipes: recipes, kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: start)
        session.plan = preview.plannedSteps
        try context.save()
    }

    private func outside(at now: Date, pausedAt: Date? = nil, pausedSeconds: TimeInterval = 0) -> CookingOutside? {
        CookingOutside.make(snapshot: CookingSnapshot(session: session, now: now), pausedAt: pausedAt, pausedSeconds: pausedSeconds, now: now)
    }

    /// Finishes steps until a hands-off one is running in the background; returns the time.
    private func advanceToRunning(_ model: CookingViewModel) -> Date {
        var now = start
        for _ in 0..<session.plan.count {
            now = now.addingTimeInterval(60)
            model.next(session, context: context, now: now)
            if !CookingSnapshot(session: session, now: now).running.isEmpty { return now }
        }
        return now
    }

    @Test("nothing to show before cooking starts")
    func notStarted() {
        #expect(outside(at: start) == nil)
    }

    @Test("shows the current step, its timer and the next step")
    func currentStep() throws {
        CookingViewModel().begin(session, context: context, now: start)
        let snapshot = CookingSnapshot(session: session, now: start)
        let current = try #require(snapshot.current)
        let state = try #require(outside(at: start.addingTimeInterval(30))).state
        #expect(state.step == current.text)
        #expect(state.dishTitle == current.dishTitle)
        #expect(state.dishEmoji == current.dishEmoji)
        #expect(state.equipment == current.equipmentLabel)
        #expect(state.timerStart == start)
        #expect(state.timerEnd == start.addingTimeInterval(TimeInterval(current.durationMin * 60)))
        #expect(!state.isPaused)
        #expect(state.next?.text == snapshot.upNext.first?.text)
        #expect(state.next?.start == snapshot.upNext.first?.plannedStart)
    }

    @Test("the current step's timer gets an alert when it runs out")
    func currentAlert() throws {
        CookingViewModel().begin(session, context: context, now: start)
        let result = try #require(outside(at: start))
        let current = try #require(CookingSnapshot(session: session, now: start).current)
        let alert = try #require(result.alerts.first { $0.id.hasSuffix(current.id.uuidString) })
        #expect(alert.fireAt == result.state.timerEnd)
        #expect(alert.body == current.text)
        #expect(alert.id.hasPrefix(CookingOutside.alertPrefix))
    }

    @Test("an overdue step keeps its 0:00 timer but gets no alert")
    func overdue() throws {
        CookingViewModel().begin(session, context: context, now: start)
        let later = start.addingTimeInterval(24 * 3600)
        let result = try #require(outside(at: later))
        #expect(result.state.timerEnd < later)
        #expect(result.alerts.isEmpty)
    }

    @Test("pause freezes the time left and drops the step alert; resume pushes the timer later")
    func pause() throws {
        CookingViewModel().begin(session, context: context, now: start)
        let current = try #require(CookingSnapshot(session: session, now: start).current)
        let total = TimeInterval(current.durationMin * 60)

        let pausedAt = start.addingTimeInterval(60)
        let paused = try #require(outside(at: start.addingTimeInterval(300), pausedAt: pausedAt))
        #expect(paused.state.pausedRemaining == total - 60)
        #expect(paused.alerts.allSatisfy { !$0.id.hasSuffix(current.id.uuidString) })

        let resumed = try #require(outside(at: start.addingTimeInterval(300), pausedSeconds: 240))
        #expect(resumed.state.pausedRemaining == nil)
        #expect(resumed.state.timerEnd == start.addingTimeInterval(total + 240))
    }

    @Test("paused clock text never goes below 0:00")
    func pausedClock() {
        var state = CookingActivityAttributes.ContentState(
            step: "s", dishTitle: "d", dishEmoji: "🍚", equipment: nil, timerStart: start, timerEnd: start,
            pausedRemaining: 402, next: nil, running: nil
        )
        #expect(state.pausedClock == "6:42")
        state.pausedRemaining = -30
        #expect(state.pausedClock == "0:00")
        #expect(state.dishLine == "d")
        state.equipment = "Burner 1"
        #expect(state.dishLine == "d · Burner 1")
    }

    @Test("a hands-off step running in the background shows and gets a done alert")
    func running() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        let now = advanceToRunning(model)
        let snapshot = CookingSnapshot(session: session, now: now)
        let soonest = try #require(snapshot.running.min { $0.endsAt < $1.endsAt })
        let result = try #require(outside(at: now))
        #expect(result.state.running?.dishTitle == soonest.step.dishTitle)
        #expect(result.state.running?.endsAt == soonest.endsAt)
        let alert = try #require(result.alerts.first { $0.id.hasSuffix(soonest.step.id.uuidString) })
        #expect(alert.title.contains("is done"))
        #expect(alert.fireAt == soonest.endsAt)
        #expect(result.alerts.map(\.fireAt) == result.alerts.map(\.fireAt).sorted())
    }

    @Test("view model starts the activity, asks for permission once, updates on done and pause, ends when finished")
    func viewModelSync() async throws {
        let alerts = RecordingCookingAlerts()
        let model = CookingViewModel()
        model.alerts = alerts
        model.begin(session, context: context, now: start)
        await model.outsideTask?.value
        #expect(await alerts.permissionRequests == 1)
        #expect(await alerts.shown.count == 1)

        // Same state again is not re-sent.
        model.syncOutside(session, now: start)
        await model.outsideTask?.value
        #expect(await alerts.shown.count == 1)

        model.togglePause(session, now: start.addingTimeInterval(10))
        await model.outsideTask?.value
        #expect(await alerts.shown.last?.state.isPaused == true)

        model.togglePause(session, now: start.addingTimeInterval(20))
        model.next(session, context: context, now: start.addingTimeInterval(60))
        await model.outsideTask?.value
        #expect(await alerts.shown.last?.state.isPaused == false)

        // Finish everything, far in the future so nothing is still running.
        var now = start.addingTimeInterval(60)
        for _ in 0..<session.plan.count {
            now = now.addingTimeInterval(24 * 3600)
            model.next(session, context: context, now: now)
        }
        await model.outsideTask?.value
        #expect(session.status == .finished)
        #expect(await alerts.ended == [session.id])
        #expect(await alerts.permissionRequests == 1)
    }
}
