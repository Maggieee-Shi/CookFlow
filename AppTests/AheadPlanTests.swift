import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Steps to do ahead")
struct AheadPlanTests {
    let container: ModelContainer
    let context: ModelContext
    let recipe: Recipe
    let session: CookSession
    let now = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        let dry = StepDraft(text: "Dry the steak overnight.", durationMin: 720, activeMin: 5, isAhead: true, quickText: "Salt it for 45 minutes.", quickMinutes: 45)
        let sear = StepDraft(text: "Sear.", durationMin: 8, activeMin: 8, equipment: .burner, dependsOn: [dry.id], doneWhen: "Brown crust", why: "Dry meat browns")
        recipe = try RecipeDraft(title: "Steak", emoji: "🥩", steps: [dry, sear]).save(into: context, updating: nil)
        session = CookSession(targetServeAt: nil, createdAt: now)
        context.insert(session)
        session.recipes = [recipe]
        try context.save()
    }

    private var dryID: UUID { recipe.orderedSteps[0].id }

    private func task() throws -> AheadTask {
        try #require(AheadPlan.undecided(in: [recipe], decisions: session.aheadDecisions, cookingStartsAt: now).first)
    }

    @Test("ahead steps aren't on tonight's timeline unless the quick version is chosen")
    func onTheDay() {
        #expect(recipe.schedulerSteps().map(\.durationMin) == [8])
        #expect(recipe.schedulerSteps(ahead: [dryID: .done]).map(\.durationMin) == [8])
        let quick = recipe.schedulerSteps(ahead: [dryID: .quick])
        #expect(quick.map(\.durationMin) == [45, 8])
        #expect(quick[1].dependsOn == [dryID])
        #expect(recipe.totalMinutes() == 8)
    }

    @Test("a recipe with only ahead steps is cooked as it is")
    func onlyAhead() {
        recipe.orderedSteps[1].isAhead = true
        #expect(recipe.aheadSteps.isEmpty)
        #expect(recipe.schedulerSteps().count == 2)
    }

    @Test("it says when to start, and how many days dinner has to move")
    func timing() throws {
        let task = try task()
        #expect(task.startBy == now.addingTimeInterval(-720 * 60))
        #expect(task.isLate(now: now))
        #expect(task.quickMinutes == 45)
        #expect(task.daysNeeded(now: now) == 1)
        let later = try #require(AheadPlan.undecided(in: [recipe], decisions: [:], cookingStartsAt: now.addingTimeInterval(86_400)).first)
        #expect(!later.isLate(now: now))
    }

    @Test("a decision is kept, and can be changed")
    func decide() throws {
        let model = PlanViewModel()
        model.decideAhead(.quick, for: try task(), in: session, context: context)
        #expect(session.aheadDecisions == [dryID: .quick])
        #expect(AheadPlan.undecided(in: [recipe], decisions: session.aheadDecisions, cookingStartsAt: now).isEmpty)
        #expect(AheadPlan.decided(in: [recipe], decisions: session.aheadDecisions).first?.decision == .quick)
        model.undecideAhead(for: recipe, in: session, context: context)
        #expect(session.aheadDecisions.isEmpty)
    }

    @Test("dinner tomorrow keeps the time of day, and picking a new time keeps the day")
    func laterDay() throws {
        let later = PlanViewModel.laterServeTime(for: try task(), asked: now.addingTimeInterval(3600), now: now)
        #expect(later == Calendar.current.date(byAdding: .day, value: 1, to: now.addingTimeInterval(3600)))
        let moved = PlanViewModel.serveDate(hourMinuteFrom: now.addingTimeInterval(7200), now: now, keeping: later)
        #expect(Calendar.current.isDate(moved, inSameDayAs: later))
    }

    @Test("the reminder is for the ahead step when that comes first")
    func reminder() throws {
        let start = now.addingTimeInterval(86_400), serve = start.addingTimeInterval(3600)
        let task = try #require(AheadPlan.next(for: session, cookingStartsAt: start, now: now))
        let draft = StartReminders.draft(for: session, startAt: start, serveAt: serve, ahead: task)
        #expect(draft.dueAt == task.startBy)
        #expect(draft.title.contains("Steak"))
        #expect(StartReminders.draft(for: session, startAt: start, serveAt: serve).dueAt == start)
    }

    @Test("long times read as hours")
    func hours() {
        #expect(StepMeta.duration(45) == "45 min")
        #expect(StepMeta.duration(720).contains("12"))
        #expect(!StepMeta.duration(720).contains("720"))
    }
}
