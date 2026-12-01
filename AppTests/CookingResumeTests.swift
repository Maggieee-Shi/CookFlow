import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Resume after the app is killed")
struct CookingResumeTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let store: CookingPauseStore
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
        let suite = "CookingResumeTests.\(UUID().uuidString)"
        store = CookingPauseStore(defaults: try #require(UserDefaults(suiteName: suite)))
    }

    /// A fresh view model, as after a relaunch.
    private func relaunched() -> CookingViewModel {
        let model = CookingViewModel()
        model.pauseStore = store
        model.restore(session)
        return model
    }

    @Test("a paused timer is still paused, at the same time left, after a relaunch")
    func pausedSurvives() throws {
        let model = relaunched()
        model.begin(session, context: context, now: start)
        model.togglePause(session, now: start.addingTimeInterval(60))
        let snapshot = CookingSnapshot(session: session, now: start.addingTimeInterval(60))
        let left = try #require(model.remaining(snapshot, now: start.addingTimeInterval(60)))

        let later = start.addingTimeInterval(600)
        let again = relaunched()
        #expect(again.isPaused)
        #expect(again.remaining(CookingSnapshot(session: session, now: later), now: later) == left)
    }

    @Test("time paused earlier still counts after a relaunch")
    func pausedSecondsSurvive() throws {
        let model = relaunched()
        model.begin(session, context: context, now: start)
        model.togglePause(session, now: start.addingTimeInterval(60))
        model.togglePause(session, now: start.addingTimeInterval(300))
        let again = relaunched()
        #expect(!again.isPaused)
        #expect(again.pausedSeconds == 240)
    }

    @Test("Done, next step and a step changed elsewhere forget the saved pause")
    func nextClears() {
        let model = relaunched()
        model.begin(session, context: context, now: start)
        model.togglePause(session, now: start.addingTimeInterval(60))
        model.next(session, context: context, now: start.addingTimeInterval(120))
        #expect(store.load(session.id) == nil)
        #expect(!relaunched().isPaused)

        model.togglePause(session, now: start.addingTimeInterval(130))
        model.clearPause(session)
        #expect(store.load(session.id) == nil)
    }

    @Test("pauses are kept per session")
    func perSession() {
        store.save(CookingPause(pausedAt: start, pausedSeconds: 5), for: session.id)
        #expect(store.load(UUID()) == nil)
        #expect(store.load(session.id) == CookingPause(pausedAt: start, pausedSeconds: 5))
    }

    @Test("the session itself, its progress and plan, is read back from the store")
    func sessionSurvives() throws {
        let model = relaunched()
        model.begin(session, context: context, now: start)
        model.next(session, context: context, now: start.addingTimeInterval(600))
        let before = CookingSnapshot(session: session, now: start.addingTimeInterval(700))

        let reopened = ModelContext(container)
        let id = session.id
        let saved = try #require(try reopened.fetch(FetchDescriptor<CookSession>(predicate: #Predicate { $0.id == id })).first)
        let after = CookingSnapshot(session: saved, now: start.addingTimeInterval(700))
        #expect(after.current?.id == before.current?.id)
        #expect(after.progress == before.progress)
        #expect(after.serveAt == before.serveAt)
    }

    @Test("at launch, only a meal mid-cook tonight is reopened")
    func launch() {
        let now = start.addingTimeInterval(60)
        #expect(CookingResume.session(in: [session], now: now) == nil)
        CookingViewModel().begin(session, context: context, now: start)
        #expect(CookingResume.session(in: [session], now: now) === session)
        session.status = .finished
        #expect(CookingResume.session(in: [session], now: now) == nil)
        session.status = .cooking
        #expect(CookingResume.session(in: [session], now: start.addingTimeInterval(24 * 3600)) == nil)
    }
}
