import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Siri cooking commands")
struct CookingIntentsTests {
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

    @Test("with nothing cooking, it says so and changes nothing")
    func nothingCooking() async {
        let reply = await CookingCommandRunner.run(.done, context: context, alerts: nil, now: start)
        #expect(reply.contains("Nothing is cooking"))
        #expect(session.progress.isEmpty)
        #expect(session.status == .planned)
    }

    @Test("advances the cooking session like Done, next step, and names the new step")
    func advances() async throws {
        CookingViewModel().begin(session, context: context, now: start)
        let before = CookingSnapshot(session: session, now: start)
        let first = try #require(before.current)
        let second = try #require(before.upNext.first)

        let now = start.addingTimeInterval(120)
        let reply = await CookingCommandRunner.run(.done, context: context, alerts: nil, now: now)

        let after = CookingSnapshot(session: session, now: now)
        #expect(after.current?.id == second.id)
        #expect(after.current?.plannedStart == now)
        #expect(session.progress.first { $0.stepID == first.id }?.finishedAt != nil)
        #expect(reply.hasPrefix("Nice! Next up: \(second.dishTitle). \(second.text)"))
    }

    @Test("updates the Live Activity")
    func updatesActivity() async {
        CookingViewModel().begin(session, context: context, now: start)
        let alerts = RecordingCookingAlerts()
        _ = await CookingCommandRunner.run(.done, context: context, alerts: alerts, now: start.addingTimeInterval(60))
        #expect(await alerts.shown.count == 1)
    }

    @Test("after the last step it says dinner is served and ends the Live Activity")
    func lastStep() async {
        CookingViewModel().begin(session, context: context, now: start)
        let alerts = RecordingCookingAlerts()
        var now = start
        var reply = ""
        // Ten minutes per step, then a few more calls while hands-off steps finish;
        // all within the evening, so the meal still counts as tonight's.
        for _ in 0..<(session.plan.count + 6) where session.status != .finished {
            now = now.addingTimeInterval(600)
            reply = await CookingCommandRunner.run(.done, context: context, alerts: alerts, now: now)
        }
        #expect(session.status == .finished)
        #expect(reply.contains("Dinner is served"))
        #expect(await alerts.ended == [session.id])
    }

    @Test("when everything has started, it says what is still running")
    func waiting() throws {
        let model = CookingViewModel()
        model.begin(session, context: context, now: start)
        var now = start
        // Done quickly on every step so a hands-off one is still running at the end.
        for _ in 0..<session.plan.count {
            now = now.addingTimeInterval(1)
            model.next(session, context: context, now: now)
        }
        let snapshot = CookingSnapshot(session: session, now: now)
        try #require(snapshot.current == nil && !snapshot.running.isEmpty)
        let reply = CookingCommandRunner.describeNow(snapshot, status: session.status)
        #expect(reply.hasPrefix("Everything is going, so take a breather."))
    }

    @Test("asking what's next reads the next step and does not move on")
    func whatsNext() async throws {
        CookingViewModel().begin(session, context: context, now: start)
        let before = CookingSnapshot(session: session, now: start)
        let next = try #require(before.upNext.first)
        let reply = await CookingCommandRunner.run(.whatsNext, context: context, alerts: nil, now: start)
        #expect(reply.hasPrefix("After this comes \(next.dishTitle). \(next.text)"))
        #expect(CookingSnapshot(session: session, now: start).current == before.current)
    }

    @Test("adding minutes, time left, repeat, pause and resume work by voice")
    func others() throws {
        let model = CookingViewModel()
        model.pauseStore = CookingPauseStore(defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard)
        model.begin(session, context: context, now: start)
        let current = try #require(CookingSnapshot(session: session, now: start).current)
        let run = { CookingCommandRunner.run($0, session: session, model: model, context: context, now: start) }
        #expect(run(.repeatStep).contains(current.text))
        #expect(run(.addMinutes(5)) == "Sure, 5 minutes more for \(current.dishTitle).")
        #expect(run(.timeLeft).contains("\(current.durationMin + 5) minutes left on this step"))
        _ = run(.pause)
        #expect(model.isPaused)
        _ = run(.pause)
        #expect(model.isPaused)
        _ = run(.resume)
        #expect(!model.isPaused)
    }
}
