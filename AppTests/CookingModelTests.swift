import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Cooking mode")
struct CookingModelTests {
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

    private var snapshot: CookingSnapshot { CookingSnapshot(session: session, now: start) }

    @Test("before starting, nothing is current and the first two steps are up next, with dish names")
    func notStarted() {
        let s = snapshot
        #expect(s.current == nil)
        #expect(s.upNext.count == 2)
        #expect(s.upNext.allSatisfy { !$0.dishTitle.isEmpty && !$0.dishEmoji.isEmpty })
        #expect(s.steps.count == session.plan.count)
        #expect(s.steps.map(\.plannedStart) == s.steps.map(\.plannedStart).sorted())
    }

    @Test("begin starts the first planned step and marks the session cooking")
    func begin() {
        let model = CookingViewModel()
        let first = snapshot.upNext.first
        model.begin(session, context: context, now: start)
        #expect(session.status == .cooking)
        #expect(CookingSnapshot(session: session, now: start).current == first)
        #expect(CookingSnapshot(session: session, now: start).progress.filter { $0 }.count == 1)
        model.begin(session, context: context, now: start.addingTimeInterval(60))
        #expect(session.progress.count == 1)
    }

    @Test("done moves to the next step; a hands-off step keeps running in the background")
    func next() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        var now = start
        // Walk until a hands-off step is finished, then check it's running.
        for _ in 0..<session.plan.count {
            let s = CookingSnapshot(session: session, now: now)
            guard let current = s.current else { break }
            now = now.addingTimeInterval(60)
            model.next(session, context: context, now: now)
            if current.isHandsOff {
                let after = CookingSnapshot(session: session, now: now)
                let running = try #require(after.running.first { $0.step.id == current.id })
                #expect(running.endsAt > now)
                return
            }
        }
        Issue.record("sample plan has no hands-off step")
    }

    @Test("after the last step and once nothing is running, the session is finished")
    func finishes() {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        var now = start
        for _ in 0..<session.plan.count {
            now = now.addingTimeInterval(60)
            model.next(session, context: context, now: now)
        }
        let later = now.addingTimeInterval(3 * 3600)
        model.finishIfDone(session, now: later)
        #expect(CookingSnapshot(session: session, now: later).isFinished)
        #expect(session.status == .finished)
    }

    @Test("status reads on time until the serve time slips, then how far behind")
    func behind() throws {
        CookingViewModel().begin(session, context: context, now: start)
        let serve = try #require(snapshot.serveAt)
        let onTime = CookingSnapshot(session: session, now: start, originalServeAt: serve)
        #expect(onTime.minutesBehind == 0)
        #expect(onTime.statusText { _ in "7:00" } == "On time · serve 7:00")
        let late = CookingSnapshot(session: session, now: start, originalServeAt: serve.addingTimeInterval(-8 * 60))
        #expect(late.minutesBehind == 8)
        #expect(late.statusText { _ in "7:08" } == "8 min behind · serve 7:08")
        #expect(CookingSnapshot(session: session, now: start).minutesBehind == 0)
    }

    @Test("the countdown runs from the step's start and stops while paused")
    func countdown() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        let s = CookingSnapshot(session: session, now: start)
        let duration = TimeInterval(try #require(s.current).durationMin * 60)
        #expect(model.remaining(s, now: start.addingTimeInterval(60)) == duration - 60)
        model.togglePause(nil, now: start.addingTimeInterval(60))
        #expect(model.remaining(s, now: start.addingTimeInterval(600)) == duration - 60)
        model.togglePause(nil, now: start.addingTimeInterval(600))
        #expect(model.remaining(s, now: start.addingTimeInterval(660)) == duration - 120)
    }

    @Test("clock text", arguments: [(402.0, "6:42"), (-65.0, "-1:05"), (0.0, "0:00")])
    func clock(_ seconds: Double, _ text: String) {
        #expect(CookingViewModel.clock(seconds) == text)
    }

    @Test("equipment reads like the frame: 'Burner 1'")
    func equipment() {
        let step = CookingStep(id: UUID(), text: "", dishTitle: "", dishEmoji: "", equipment: .burner, equipmentUnit: 0,
                               plannedStart: start, plannedEnd: start, durationMin: 1, activeMin: 1)
        #expect(step.equipmentLabel == "Burner 1")
    }
}
