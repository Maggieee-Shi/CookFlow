import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Re-plan while cooking")
struct CookingReplanTests {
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

    private func snapshot(_ now: Date, _ model: CookingViewModel? = nil) -> CookingSnapshot {
        CookingSnapshot(session: session, now: now, originalServeAt: model?.originalServeAt(session, context: context))
    }

    @Test("finishing a step on time keeps the serve time")
    func onTime() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        let before = snapshot(start, model)
        let first = try #require(before.current)
        let done = start.addingTimeInterval(TimeInterval(first.activeMin * 60))
        model.next(session, context: context, now: done)
        let after = snapshot(done, model)
        #expect(after.serveAt == before.serveAt)
        #expect(after.minutesBehind == 0)
        #expect(after.statusText { _ in "7:00" }.hasPrefix("On time"))
    }

    @Test("finishing a step late moves the remaining steps and the serve time later")
    func late() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        let before = snapshot(start, model)
        let originalServe = try #require(before.serveAt)
        let first = try #require(before.current)
        let lateBy: TimeInterval = 20 * 60
        let done = start.addingTimeInterval(TimeInterval(first.durationMin * 60) + lateBy)
        model.next(session, context: context, now: done)

        let after = snapshot(done, model)
        let serve = try #require(after.serveAt)
        #expect(serve > originalServe)
        #expect(after.minutesBehind > 0)
        #expect(after.minutesBehind == Int((serve.timeIntervalSince(originalServe) / 60).rounded()))
        #expect(after.statusText { _ in "7:20" } == "\(after.minutesBehind) min behind · serve 7:20")
        // The step just started is fixed at its real start; nothing left starts in the past.
        let current = try #require(after.current)
        #expect(current.plannedStart == done)
        #expect(after.upNext.allSatisfy { $0.plannedStart >= done })
        // The new plan is saved with the session.
        #expect(session.plan.map(\.end).max() == serve)
    }

    @Test("a dish waiting on a late step keeps its order")
    func keepsDependencies() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        var now = start
        for _ in 0..<3 {
            guard let current = snapshot(now).current else { break }
            now = now.addingTimeInterval(TimeInterval(current.durationMin * 60) + 15 * 60)
            model.next(session, context: context, now: now)
        }
        let planned = Dictionary(uniqueKeysWithValues: session.plan.map { ($0.stepID, $0) })
        for recipe in session.recipes ?? [] {
            for step in recipe.orderedSteps {
                for dependency in step.dependsOn ?? [] {
                    let a = try #require(planned[dependency.id]), b = try #require(planned[step.id])
                    #expect(a.end <= b.start)
                }
            }
        }
    }

    @Test("starting cooking late moves the plan; with a serve time asked for, it shows behind that time")
    func lateStart() throws {
        let firstPlanned = try #require(session.plan.map(\.start).min())
        session.targetServeAt = try #require(session.plan.map(\.end).max())
        let model = CookingViewModel()
        let now = firstPlanned.addingTimeInterval(25 * 60)
        model.begin(session, context: context, now: now)
        let after = snapshot(now, model)
        #expect(after.current?.plannedStart == now)
        #expect(after.minutesBehind >= 1)
    }

    @Test("Siri's next step re-plans too")
    func intent() async throws {
        CookingViewModel().begin(session, context: context, now: start)
        let originalServe = try #require(snapshot(start).serveAt)
        let first = try #require(snapshot(start).current)
        let done = start.addingTimeInterval(TimeInterval(first.durationMin * 60) + 30 * 60)
        _ = await CookingCommandRunner.run(.done, context: context, alerts: nil, now: done)
        #expect(try #require(snapshot(done).serveAt) > originalServe)
    }

    @Test("opening cooking mode again re-plans a plan that fell behind")
    func refresh() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        let originalServe = try #require(snapshot(start).serveAt)
        // Away for an hour on the first step.
        let later = start.addingTimeInterval(3600 * 2)
        model.refresh(session, context: context, now: later)
        #expect(try #require(snapshot(later).serveAt) > originalServe)
        #expect(snapshot(later).upNext.allSatisfy { $0.plannedStart >= later })
    }

    @Test("the serve time is never before a step still running in the background")
    func serveAfterRunning() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        var now = start
        for _ in 0..<session.plan.count {
            now = now.addingTimeInterval(1)
            model.next(session, context: context, now: now)
        }
        let s = snapshot(now)
        let running = try #require(s.running.map(\.endsAt).max())
        #expect(try #require(s.serveAt) >= running)
    }

    @Test("if the scheduler fails, the old plan stays")
    func schedulerFails() throws {
        let model = CookingViewModel()
        model.replanner = CookingReplanner(scheduler: MockScheduler(result: .failure(.cycle([]))))
        model.begin(session, context: context, now: start)
        let plan = session.plan
        model.next(session, context: context, now: start.addingTimeInterval(3600))
        #expect(session.plan == plan)
    }

    @Test("the original serve time is the asked-for one, or the first plan's from when cooking began")
    func originalServe() throws {
        let replanner = CookingReplanner()
        let kitchen = KitchenSetup.kitchen(from: [])
        #expect(replanner.originalServeAt(session, kitchen: kitchen) == nil)
        CookingViewModel().begin(session, context: context, now: start)
        let serve = try #require(replanner.originalServeAt(session, kitchen: kitchen))
        #expect(serve == session.plan.map(\.end).max())
        let asked = start.addingTimeInterval(5 * 3600)
        session.targetServeAt = asked
        #expect(replanner.originalServeAt(session, kitchen: kitchen) == asked)
    }
}
