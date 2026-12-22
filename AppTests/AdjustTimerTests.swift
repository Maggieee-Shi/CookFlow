import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Changing timers while cooking")
struct AdjustTimerTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let model = CookingViewModel()
    let start = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        session = CookSession(targetServeAt: nil, createdAt: start)
        context.insert(session)
        session.recipes = SampleData.insertRecipes(into: context)
        let preview = try TimelinePlanner.preview(recipes: session.recipes ?? [], kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: start)
        session.plan = preview.plannedSteps
        try context.save()
        model.pauseStore = CookingPauseStore(defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard)
        model.begin(session, context: context, now: start)
    }

    private func snapshot(_ now: Date) -> CookingSnapshot {
        CookingSnapshot(session: session, now: now, originalServeAt: model.originalServeAt(session, context: context))
    }

    /// Cooks each step on time until something runs by itself; returns the time then.
    private func cookUntilRunning() throws -> Date {
        var now = start
        for _ in 0..<20 where snapshot(now).running.isEmpty {
            let current = try #require(snapshot(now).current)
            now = max(now, current.plannedStart).addingTimeInterval(TimeInterval(max(1, current.isHandsOff ? current.activeMin : current.durationMin) * 60))
            model.next(session, context: context, now: now)
        }
        return now
    }

    @Test("five more minutes on the current step makes its timer and dinner later")
    func addToCurrent() throws {
        let before = snapshot(start), current = try #require(before.current)
        let left = try #require(model.remaining(before, now: start))
        model.adjust(current.id, byMinutes: 5, in: session, context: context, now: start)
        let after = snapshot(start)
        #expect(model.remaining(after, now: start) == left + 300)
        #expect(after.current?.isHandsOff == current.isHandsOff)
        #expect(try #require(after.serveAt) >= #require(before.serveAt))
    }

    @Test("adding time and taking it off again leaves dinner where it was")
    func roundTrip() throws {
        let before = snapshot(start), id = try #require(before.current?.id)
        for minutes in [5, 5, -5, -5] { model.adjust(id, byMinutes: minutes, in: session, context: context, now: start) }
        #expect(snapshot(start).serveAt == before.serveAt)
        #expect(snapshot(start).minutesBehind == 0)
        #expect(model.remaining(snapshot(start), now: start) == model.remaining(before, now: start))
    }

    @Test("time can't be taken off past zero")
    func noNegative() throws {
        let id = try #require(snapshot(start).current?.id)
        let left = try #require(model.remaining(snapshot(start), now: start))
        let late = start.addingTimeInterval(left - 90)
        #expect(!model.canAdjust(id, byMinutes: -5, snapshot: snapshot(late), now: late))
        #expect(model.canAdjust(id, byMinutes: -1, snapshot: snapshot(late), now: late))
        model.adjust(id, byMinutes: -5, in: session, context: context, now: late)
        #expect(model.remaining(snapshot(late), now: late) == 90)
    }

    @Test("a background timer moves by the minutes asked for, both ways")
    func background() throws {
        let now = try cookUntilRunning()
        let running = try #require(snapshot(now).running.first)
        model.adjust(running.step.id, byMinutes: 5, in: session, context: context, now: now)
        let longer = try #require(snapshot(now).running.first { $0.step.id == running.step.id })
        #expect(longer.endsAt == running.endsAt.addingTimeInterval(300))
        #expect(longer.total == running.total + 300)
        #expect(try #require(snapshot(now).serveAt) >= longer.endsAt)
        model.adjust(running.step.id, byMinutes: -5, in: session, context: context, now: now)
        #expect(snapshot(now).running.first { $0.step.id == running.step.id }?.endsAt == running.endsAt)
    }

    @Test("ending a background timer stops it now; undo brings it back")
    func endAndUndo() throws {
        let now = try cookUntilRunning()
        let running = try #require(snapshot(now).running.first)
        model.endNow(running.step.id, in: session, context: context, now: now)
        #expect(!snapshot(now).running.contains { $0.step.id == running.step.id })
        #expect(session.finished[running.step.id] == now)
        #expect(model.undo != nil)
        model.undoEnd(in: session, context: context, now: now.addingTimeInterval(3))
        #expect(snapshot(now).running.first { $0.step.id == running.step.id }?.endsAt == running.endsAt)
        #expect(model.undo == nil)
    }

    @Test("ending the current timer moves on without leaving it running; undo goes back to it")
    func endCurrent() throws {
        let current = try #require(snapshot(start).current)
        let now = start.addingTimeInterval(60)
        model.endNow(current.id, in: session, context: context, now: now)
        #expect(session.finished[current.id] == now)
        #expect(snapshot(now).current?.id != current.id)
        model.undoEnd(in: session, context: context, now: now)
        #expect(snapshot(now).current?.id == current.id)
    }

    @Test("an old saved step with no change decodes, and changes add up")
    func saved() throws {
        let id = UUID()
        let old = try JSONDecoder().decode(StepProgress.self, from: Data(#"{"stepID":"\#(id.uuidString)"}"#.utf8))
        #expect(old.adjustedMinutes == nil)
        session.adjust(id, byMinutes: 5)
        session.adjust(id, byMinutes: -1)
        #expect(session.adjustedMinutes[id] == 4)
    }
}
