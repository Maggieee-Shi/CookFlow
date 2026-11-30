import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Tonight's meal")
struct TonightTests {
    let container: ModelContainer
    let context: ModelContext
    let recipes: [Recipe]
    let now = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        recipes = SampleData.insertRecipes(into: context)
    }

    private func session(_ status: CookSessionStatus, created: TimeInterval, planEnd: Date? = nil) -> CookSession {
        let s = CookSession(targetServeAt: nil, createdAt: now.addingTimeInterval(created))
        context.insert(s)
        s.recipes = [recipes[0]]
        s.status = status
        if let planEnd { s.plan = [PlannedStep(stepID: UUID(), start: planEnd.addingTimeInterval(-600), end: planEnd, equipmentUnit: nil)] }
        return s
    }

    @Test("a planned meal is tonight until it's cooked, however old")
    func planned() {
        let s = session(.planned, created: -3 * 86_400)
        #expect(Tonight.session(in: [s], now: now) === s)
    }

    @Test("a cooking meal stays tonight until 3 hours after its timeline ends")
    func cooking() {
        let s = session(.cooking, created: -3600, planEnd: now)
        #expect(Tonight.session(in: [s], now: now.addingTimeInterval(2 * 3600)) === s)
        #expect(Tonight.session(in: [s], now: now.addingTimeInterval(4 * 3600)) == nil)
    }

    @Test("finished and abandoned meals are never tonight")
    func done() {
        #expect(Tonight.session(in: [session(.finished, created: 0), session(.abandoned, created: 1)], now: now) == nil)
    }

    @Test("the newest active meal wins; a stale cooking one doesn't hide a new plan")
    func newest() {
        let stale = session(.cooking, created: 100, planEnd: now.addingTimeInterval(-86_400))
        let plan = session(.planned, created: 0)
        #expect(Tonight.session(in: [stale, plan], now: now) === plan)
        let newer = session(.planned, created: 200)
        #expect(Tonight.session(in: [stale, plan, newer], now: now) === newer)
    }

    @Test("Recipes, recipe detail and Plan all see the same meal")
    func agree() {
        let s = session(.cooking, created: 0, planEnd: now)
        let sessions = [s, session(.finished, created: 50)]
        #expect(PlanViewModel.tonight(in: sessions, now: now) === s)
        #expect(RecipeDetailViewModel.tonightSession(in: sessions, now: now) === s)
        #expect(LibraryViewModel().tonight(from: sessions, now: now)?.dishCount == 1)
    }

    @Test("dishes picked while a meal is cooking start a new plan instead of changing it")
    func newPlanWhileCooking() throws {
        let cooking = session(.cooking, created: -60, planEnd: now.addingTimeInterval(3600))
        try context.save()
        let model = PlanViewModel()
        model.beginPicking(from: nil)
        model.togglePick(recipes[1])
        try model.applyPicks(from: recipes, sessions: try context.fetch(FetchDescriptor<CookSession>()), context: context, now: now)
        let all = try context.fetch(FetchDescriptor<CookSession>())
        #expect(all.count == 2)
        #expect(cooking.recipes?.map(\.id) == [recipes[0].id])
        #expect(Tonight.session(in: all, now: now)?.status == .planned)
    }
}
