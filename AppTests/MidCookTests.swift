import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

/// A meal is on the stove: stop it, or add another dish to it.
@MainActor
@Suite("Changing a meal while it cooks")
struct MidCookTests {
    let container: ModelContainer
    let context: ModelContext
    let recipes: [Recipe]
    let session: CookSession
    let cooking = CookingViewModel()
    let start = Date()

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        recipes = SampleData.insertRecipes(into: context)
        session = CookSession(targetServeAt: nil, createdAt: start)
        context.insert(session)
        session.recipes = [recipes[0]]
        let preview = try TimelinePlanner.preview(recipes: [recipes[0]], kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: start)
        try PlanViewModel().startCooking(preview, session: session, context: context)
        cooking.begin(session, context: context, now: start)
    }

    private func sessions() throws -> [CookSession] { try context.fetch(FetchDescriptor<CookSession>()) }

    @Test("a new dish is asked about first, and nothing changes until then")
    func asks() throws {
        let plan = session.plan
        #expect(try RecipeDetailViewModel(recipe: recipes[1]).addToTonight(sessions: sessions(), context: context, now: start) == .alreadyCooking)
        let check = RecipeCheckModel(RecipeToCheck(draft: RecipeDraft(title: "New dish", steps: [StepDraft(text: "Fry", durationMin: 5)])), recipes: [])
        #expect(try check.addToTonight(sessions: sessions(), context: context, now: start) == .alreadyCooking)
        #expect(try sessions().count == 1)
        #expect(try context.fetch(FetchDescriptor<Recipe>()).count == recipes.count)
        #expect(session.plan == plan)
    }

    @Test("a dish that joins is planned with the rest, and what is done stays done")
    func join() throws {
        let first = try #require(CookingSnapshot(session: session, now: start).current)
        let later = start.addingTimeInterval(TimeInterval(first.durationMin * 60))
        cooking.next(session, context: context, now: later)
        let progress = session.progress
        #expect(try RecipeDetailViewModel(recipe: recipes[1]).addToTonight(sessions: sessions(), midCook: .join, context: context, now: later) == .added)

        #expect(try sessions().count == 1)
        #expect(session.status == .cooking)
        #expect(session.progress == progress)
        #expect(session.recipes?.count == 2)
        let planned = Dictionary(uniqueKeysWithValues: session.plan.map { ($0.stepID, $0) })
        for step in recipes[1].schedulerSteps() { #expect(try #require(planned[step.id]).start >= later) }
        // More to cook isn't "behind".
        let now = CookingSnapshot(session: session, now: later, originalServeAt: CookingViewModel().originalServeAt(session, context: context))
        #expect(now.minutesBehind == 0)
        #expect(TimelinePlanner.cooking(session)?.lanes.count == 2)
        #expect(try RecipeDetailViewModel(recipe: recipes[1]).addToTonight(sessions: sessions(), midCook: .join, context: context, now: later) == .alreadyAdded)
    }

    @Test("a dish added when only timers are left gets its first step in front of the cook")
    func joinWhileWaiting() throws {
        var now = start
        while let current = CookingSnapshot(session: session, now: now).current {
            now = now.addingTimeInterval(TimeInterval(max(1, current.activeMin) * 60))
            cooking.next(session, context: context, now: now)
        }
        guard session.status == .cooking else { Issue.record("expected a timer to be left"); return }
        try MidCook.join(recipes[1], servings: 2, to: session, context: context, now: now)
        #expect(CookingSnapshot(session: session, now: now).current == nil)
        CookingViewModel().begin(session, context: context, now: now)
        #expect(CookingSnapshot(session: session, now: now).current?.dishTitle == recipes[1].title)
    }

    @Test("starting new stops the meal and plans only the new dish")
    func startNew() throws {
        #expect(try RecipeDetailViewModel(recipe: recipes[1]).addToTonight(sessions: sessions(), midCook: .startNew, context: context, now: start) == .added)
        #expect(session.status == .abandoned)
        let tonight = try #require(Tonight.session(in: sessions(), now: start))
        #expect(tonight.status == .planned)
        #expect(tonight.recipes?.map(\.id) == [recipes[1].id])
        // The next dish of the same request joins the new plan without another question.
        #expect(try RecipeDetailViewModel(recipe: recipes[2]).addToTonight(sessions: sessions(), context: context, now: start) == .added)
        #expect(tonight.recipes?.count == 2)
    }

    @Test("a meal holds at most four dishes, also while cooking")
    func full() throws {
        let extra = (0..<3).map { index in
            let recipe = Recipe(title: "Dish \(index)")
            context.insert(recipe)
            return recipe
        }
        session.recipes = [recipes[0]] + extra
        #expect(try RecipeDetailViewModel(recipe: recipes[1]).addToTonight(sessions: sessions(), midCook: .join, context: context, now: start) == .full)
    }

    @Test("a dish the kitchen can't make changes nothing and leaves no recipe behind")
    func impossible() throws {
        KitchenSetup.setCount(0, for: .oven, existing: [], in: context)
        let plan = session.plan
        let check = RecipeCheckModel(RecipeToCheck(draft: RecipeDraft(title: "Roast", steps: [StepDraft(text: "Roast", durationMin: 40, equipment: .oven)])), recipes: [])
        #expect(throws: TimelineProblem.self) { try check.addToTonight(sessions: sessions(), midCook: .join, context: context, now: start) }
        #expect(session.plan == plan)
        #expect(session.recipes?.count == 1)
        #expect(try context.fetch(FetchDescriptor<Recipe>()).count == recipes.count)
    }

    @Test("ahead steps take the quick way when joining; without one the cook is warned")
    func ahead() throws {
        let dish = try #require(StarterLibrary.shared.dishes.first { $0.id == "crying_tiger" })
        let check = RecipeCheckModel(RecipeToCheck(draft: dish.draft(.english)), recipes: [])
        #expect(try check.addToTonight(sessions: sessions(), midCook: .join, context: context, now: start) == .added)
        #expect(!session.aheadDecisions.isEmpty)
        let long = StepDraft(text: "Marinate overnight", durationMin: 600, isAhead: true)
        let fry = StepDraft(text: "Fry", durationMin: 5)
        #expect(MidCook.needsWorkAhead([long, fry]))
        #expect(!MidCook.needsWorkAhead([fry]))
        #expect(!MidCook.needsWorkAhead([long]))
    }

    @Test("stopping ends the timers and leaves nothing for tonight or the diary")
    func stop() async throws {
        let alerts = RecordingCookingAlerts()
        cooking.alerts = alerts
        cooking.syncOutside(session, now: start)
        cooking.stop(session, context: context, now: start)
        await cooking.outsideTask?.value
        #expect(await alerts.ended == [session.id])
        #expect(session.status == .abandoned)
        #expect(try Tonight.session(in: sessions(), now: start) == nil)
        #expect(CookingResume.session(in: try sessions(), now: start) == nil)
        #expect(Diary.entries(from: try sessions()).isEmpty)
    }

    @Test("starting a meal stops an older one, but not itself")
    func oneAtATime() throws {
        let other = CookSession(targetServeAt: nil, createdAt: start.addingTimeInterval(60))
        context.insert(other)
        other.status = .cooking
        #expect(try MidCook.stop(sessions(), except: other, context: context) == [session.id])
        #expect(other.status == .cooking)
    }
}
