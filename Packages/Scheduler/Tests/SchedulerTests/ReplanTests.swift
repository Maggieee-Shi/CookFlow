import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
/// A moment `m` minutes after `t0`.
private func at(_ m: Int) -> Date { t0.addingTimeInterval(TimeInterval(m * 60)) }

private func step(
    _ dish: UUID,
    duration: Int,
    active: Int = 0,
    equipment: EquipmentKind? = nil,
    dependsOn: [SchedulerStep] = [],
    canHold: Int = 0
) -> SchedulerStep {
    SchedulerStep(
        id: UUID(), dishID: dish, durationMin: duration, activeMin: active,
        equipment: equipment, dependsOn: dependsOn.map(\.id), canHoldMin: canHold
    )
}

/// Rice (wash 5 → cook 40 in the rice cooker → rest 10) and a 6-minute stir-fry, served at minute 120.
/// Planned: wash 65–70, cook 70–110, rest 110–120, fry 114–120.
private struct RiceAndFry {
    let rice = UUID(), stirFry = UUID()
    let wash: SchedulerStep, cook: SchedulerStep, rest: SchedulerStep, fry: SchedulerStep
    let kitchen = Kitchen(equipment: [.riceCooker: 1, .burner: 1])
    var steps: [SchedulerStep] { [wash, cook, rest, fry] }

    init() {
        wash = step(rice, duration: 5, active: 5)
        cook = step(rice, duration: 40, equipment: .riceCooker, dependsOn: [wash])
        rest = step(rice, duration: 10, dependsOn: [cook])
        fry = step(stirFry, duration: 6, active: 6, equipment: .burner)
    }

    func plan() throws -> Plan {
        try CookScheduler().plan(steps: steps, kitchen: kitchen, serveAt: at(120), now: t0)
    }

    func replan(
        _ plan: Plan, finished: [UUID: Date] = [:], inProgress: [UUID: Date] = [:], now: Date
    ) throws -> Plan {
        try CookScheduler().replan(
            plan, steps: steps, kitchen: kitchen, finished: finished, inProgress: inProgress, now: now
        )
    }
}

@Suite("Re-planning during cooking")
struct ReplanTests {
    fileprivate let meal = RiceAndFry()

    @Test("the starting plan is the one these tests assume")
    func startingPlan() throws {
        let plan = try meal.plan()
        #expect(try placed(plan, meal.wash).start == at(65))
        #expect(try placed(plan, meal.cook).start == at(70))
        #expect(try placed(plan, meal.rest).start == at(110))
        #expect(try placed(plan, meal.fry).start == at(114))
    }

    @Test("nothing has happened yet: the plan comes back unchanged")
    func nothingChanged() throws {
        let plan = try meal.plan()
        #expect(try meal.replan(plan, now: at(65)) == plan)
    }

    // Acceptance
    @Test("a step finishing 5 min late pushes its dependents, and the other dish moves to land with it")
    func lateStepPushesDependents() throws {
        let plan = try meal.replan(meal.plan(), finished: [meal.wash.id: at(75)], now: at(75))

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        #expect(try placed(plan, meal.wash) == ScheduledStep(stepID: meal.wash.id, start: at(65), end: at(75), equipmentUnit: nil))
        #expect(try placed(plan, meal.cook).start == at(75))
        #expect(try placed(plan, meal.rest).end == at(125))
        #expect(try placed(plan, meal.fry).end == at(125))
        #expect(plan.serveAt == at(125))
        #expect(plan.startAt == at(65))
    }

    // Acceptance
    @Test("finished steps never move, however often the plan is redone")
    func finishedStepsNeverMove() throws {
        let first = try meal.replan(meal.plan(), finished: [meal.wash.id: at(75)], now: at(75))
        let second = try meal.replan(
            first, finished: [meal.wash.id: at(75)], inProgress: [meal.cook.id: at(76)], now: at(80)
        )

        try expectValid(second, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        #expect(try placed(second, meal.wash) == placed(first, meal.wash))
        #expect(try placed(second, meal.cook).end == at(116))
        #expect(try placed(second, meal.rest).start == at(116))
        #expect(second.serveAt == at(126))
    }

    @Test("a step finishing early keeps the serve time; later steps don't run ahead")
    func earlyFinishKeepsServeTime() throws {
        let plan = try meal.replan(meal.plan(), finished: [meal.wash.id: at(68)], now: at(68))

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        #expect(try placed(plan, meal.wash).end == at(68))
        #expect(try placed(plan, meal.cook).start == at(70))
        #expect(plan.serveAt == at(120))
    }

    @Test("an in-progress step keeps running from when it really started, on the same unit")
    func inProgressKeepsRunning() throws {
        let original = try meal.plan()
        let plan = try meal.replan(
            original, finished: [meal.wash.id: at(71)], inProgress: [meal.cook.id: at(72)], now: at(80)
        )

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        let cook = try placed(plan, meal.cook)
        #expect(cook.start == at(72))
        #expect(cook.end == at(112))
        #expect(cook.equipmentUnit == (try placed(original, meal.cook).equipmentUnit))
        #expect(try placed(plan, meal.rest).start == at(112))
        #expect(plan.serveAt == at(122))
    }

    @Test("an overdue in-progress step is assumed to finish now, and what follows waits for it")
    func overdueInProgress() throws {
        let plan = try meal.replan(
            meal.plan(), finished: [meal.wash.id: at(70)], inProgress: [meal.cook.id: at(70)], now: at(115)
        )

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.cook.id])
        #expect(try placed(plan, meal.cook).end == at(115))
        #expect(try placed(plan, meal.rest).start == at(115))
        #expect(try placed(plan, meal.fry).end == at(125))
        #expect(plan.serveAt == at(125))
    }

    @Test("steps the cook hasn't started yet never start in the past")
    func behindScheduleStartsNow() throws {
        let plan = try meal.replan(meal.plan(), now: at(67))

        try expectValid(plan, meal.steps, meal.kitchen)
        #expect(try placed(plan, meal.wash).start == at(67))
        #expect(plan.steps.allSatisfy { $0.start >= at(67) })
        #expect(plan.serveAt == at(122))
    }

    @Test("an in-progress step keeps its equipment until it ends")
    func inProgressHoldsEquipment() throws {
        // One burner. Planned: simmer 85–115, sauce 115–120. The simmer starts 5 min late.
        let simmer = step(UUID(), duration: 30, equipment: .burner, canHold: 20)
        let sauce = step(UUID(), duration: 5, active: 5, equipment: .burner)
        let steps = [simmer, sauce]
        let kitchen = Kitchen(equipment: [.burner: 1])
        let scheduler = CookScheduler()
        let original = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: at(120), now: t0)
        #expect(try placed(original, simmer).start == at(85))

        let plan = try scheduler.replan(
            original, steps: steps, kitchen: kitchen, finished: [:], inProgress: [simmer.id: at(90)], now: at(95)
        )

        try expectValid(plan, steps, kitchen)
        #expect(try placed(plan, sauce).start == at(120))
        #expect(plan.serveAt == at(125))
    }

    @Test("an in-progress hands-on step keeps the cook's hands busy")
    func inProgressHoldsHands() throws {
        // Planned: chop 90–100, knead 100–120. The cook skipped ahead and is kneading at 100.
        let knead = step(UUID(), duration: 20, active: 20)
        let chop = step(UUID(), duration: 10, active: 10)
        let steps = [knead, chop]
        let kitchen = Kitchen(equipment: [:])
        let scheduler = CookScheduler()
        let original = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: at(120), now: t0)
        #expect(try placed(original, chop).start == at(90))

        let plan = try scheduler.replan(
            original, steps: steps, kitchen: kitchen, finished: [:], inProgress: [knead.id: at(100)], now: at(100)
        )

        try expectValid(plan, steps, kitchen)
        #expect(try placed(plan, knead).equipmentUnit == nil)
        #expect(try placed(plan, chop).start == at(120))
        #expect(plan.serveAt == at(130))
    }

    @Test("when everything is finished, the plan serves when the last step finished")
    func allFinished() throws {
        let finished = [
            meal.wash.id: at(70), meal.cook.id: at(110), meal.rest.id: at(123), meal.fry.id: at(121),
        ]
        let plan = try meal.replan(meal.plan(), finished: finished, now: at(123))

        #expect(plan.serveAt == at(123))
        #expect(plan.startAt == at(65))
        #expect(try placed(plan, meal.rest).end == at(123))
        #expect(try placed(plan, meal.fry).start == at(114))
    }

    @Test("a step the cook skipped is still planned, and nothing crashes")
    func skippedStep() throws {
        // Cooking the rice without washing it first.
        let plan = try meal.replan(meal.plan(), inProgress: [meal.cook.id: at(60)], now: at(60))

        try expectValid(plan, meal.steps, meal.kitchen, unordered: [meal.cook.id])
        #expect(try placed(plan, meal.cook).end == at(100))
        #expect(try placed(plan, meal.wash).start >= at(60))
        #expect(plan.serveAt == at(120))
    }

    @Test("unknown ids are ignored; a step both finished and in progress counts as finished")
    func unknownAndConflictingIDs() throws {
        let plan = try meal.replan(
            meal.plan(),
            finished: [meal.wash.id: at(75), UUID(): at(10)],
            inProgress: [meal.wash.id: at(70), UUID(): at(10)],
            now: at(75)
        )

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        #expect(try placed(plan, meal.wash).end == at(75))
        #expect(plan.serveAt == at(125))
    }

    @Test("steps missing from the old plan: finished ones start when they ended, running ones get unit 0")
    func stepsMissingFromPlan() throws {
        let empty = Plan(steps: [], startAt: t0, serveAt: at(120))
        let plan = try meal.replan(
            empty, finished: [meal.wash.id: at(70)], inProgress: [meal.cook.id: at(70)], now: at(80)
        )

        try expectValid(plan, meal.steps, meal.kitchen, stretched: [meal.wash.id])
        #expect(try placed(plan, meal.wash).start == at(70))
        #expect(try placed(plan, meal.cook).equipmentUnit == 0)
        #expect(try placed(plan, meal.rest).end == at(120))
    }

    @Test("no steps gives an empty plan at the old serve time")
    func noSteps() throws {
        let plan = try CookScheduler().replan(
            Plan(steps: [], startAt: t0, serveAt: at(120)),
            steps: [], kitchen: Kitchen(equipment: [:]), finished: [:], inProgress: [:], now: at(5)
        )
        #expect(plan == Plan(steps: [], startAt: at(120), serveAt: at(120)))
    }

    @Test("invalid steps throw the validator's first error")
    func invalidInputThrows() throws {
        let bad = SchedulerStep(
            id: UUID(), dishID: UUID(), durationMin: 0, activeMin: 0,
            equipment: nil, dependsOn: [], canHoldMin: 0
        )
        #expect(throws: SchedulerError.invalidDuration(step: bad.id)) {
            try CookScheduler().replan(
                Plan(steps: [], startAt: t0, serveAt: t0),
                steps: [bad], kitchen: Kitchen(equipment: [:]), finished: [:], inProgress: [:], now: t0
            )
        }
    }

    @Test("MockScheduler.replan returns its canned result")
    func mockReplan() throws {
        let canned = Plan(steps: [], startAt: t0, serveAt: at(30))
        let mock = MockScheduler(result: .success(canned))
        #expect(
            try mock.replan(canned, steps: [], kitchen: Kitchen(equipment: [:]), finished: [:], inProgress: [:], now: t0)
                == canned
        )
    }
}
