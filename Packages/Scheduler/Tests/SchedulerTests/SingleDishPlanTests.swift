import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

private let dish = UUID()
private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
private let kitchen = Kitchen(equipment: [.burner: 2, .riceCooker: 1])

private func step(
    _ id: UUID = UUID(),
    duration: Int,
    active: Int = 0,
    equipment: EquipmentKind? = nil,
    dependsOn: [UUID] = []
) -> SchedulerStep {
    SchedulerStep(
        id: id, dishID: dish, durationMin: duration, activeMin: active,
        equipment: equipment, dependsOn: dependsOn, canHoldMin: 0
    )
}

private func minutes(_ m: Int) -> TimeInterval { TimeInterval(m * 60) }

private func scheduled(_ plan: Plan, _ id: UUID) throws -> ScheduledStep {
    try #require(plan.steps.first { $0.stepID == id })
}

/// Every step starts no earlier than each of its dependencies ends.
private func expectDependenciesRespected(_ plan: Plan, _ steps: [SchedulerStep]) throws {
    for s in steps {
        let placed = try scheduled(plan, s.id)
        for dep in s.dependsOn {
            #expect(try scheduled(plan, dep).end <= placed.start)
        }
    }
}

@Suite("Planning: single dish")
struct SingleDishPlanTests {
    let scheduler = CookScheduler()

    // Wash rice (5) → cook rice (40) → rest (10)
    let wash = step(duration: 5, active: 5)

    @Test("a 3-step linear recipe ends exactly at serveAt, back to back")
    func linearEndsAtServeAt() throws {
        let cook = step(duration: 40, equipment: .riceCooker, dependsOn: [wash.id])
        let rest = step(duration: 10, dependsOn: [cook.id])
        let serveAt = now.addingTimeInterval(minutes(120))

        let plan = try scheduler.plan(steps: [wash, cook, rest], kitchen: kitchen, serveAt: serveAt, now: now)

        #expect(plan.serveAt == serveAt)
        #expect(try scheduled(plan, rest.id).end == serveAt)
        #expect(try scheduled(plan, rest.id).start == serveAt.addingTimeInterval(-minutes(10)))
        #expect(try scheduled(plan, cook.id).end == scheduled(plan, rest.id).start)
        #expect(try scheduled(plan, cook.id).start == serveAt.addingTimeInterval(-minutes(50)))
        #expect(try scheduled(plan, wash.id).end == scheduled(plan, cook.id).start)
        #expect(try scheduled(plan, wash.id).start == serveAt.addingTimeInterval(-minutes(55)))
        #expect(plan.startAt == serveAt.addingTimeInterval(-minutes(55)))
    }

    @Test("with no serveAt the plan starts now and serves when the last step ends")
    func startNow() throws {
        let cook = step(duration: 40, equipment: .riceCooker, dependsOn: [wash.id])
        let rest = step(duration: 10, dependsOn: [cook.id])

        let plan = try scheduler.plan(steps: [wash, cook, rest], kitchen: kitchen, serveAt: nil, now: now)

        #expect(plan.startAt == now)
        #expect(try scheduled(plan, wash.id).start == now)
        #expect(plan.serveAt == now.addingTimeInterval(minutes(55)))
        #expect(try scheduled(plan, rest.id).end == plan.serveAt)
    }

    @Test("parallel branches each finish as late as possible, just before the step that needs them")
    func branchesFinishJustInTime() throws {
        // chop (5) ─┐
        //           ├─▶ stir-fry (8)
        // marinate (20) ┘
        let chop = step(duration: 5, active: 5)
        let marinate = step(duration: 20)
        let fry = step(duration: 8, active: 8, equipment: .burner, dependsOn: [chop.id, marinate.id])
        let steps = [chop, marinate, fry]
        let serveAt = now.addingTimeInterval(minutes(60))

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        let fryStart = serveAt.addingTimeInterval(-minutes(8))
        #expect(try scheduled(plan, fry.id).end == serveAt)
        #expect(try scheduled(plan, chop.id).end == fryStart)
        #expect(try scheduled(plan, marinate.id).end == fryStart)
        #expect(plan.startAt == fryStart.addingTimeInterval(-minutes(20)))
        try expectDependenciesRespected(plan, steps)
    }

    @Test("a step feeding two later steps ends before the earlier of them")
    func sharedDependencyEndsBeforeEarliestDependent() throws {
        // boil (10) ─▶ blanch (3) ─▶ plate (2)
        //        └──────────────────▶ plate
        let boil = step(duration: 10)
        let blanch = step(duration: 3, active: 3, dependsOn: [boil.id])
        let plate = step(duration: 2, active: 2, dependsOn: [boil.id, blanch.id])
        let steps = [boil, blanch, plate]
        let serveAt = now.addingTimeInterval(minutes(30))

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        #expect(try scheduled(plan, plate.id).start == serveAt.addingTimeInterval(-minutes(2)))
        #expect(try scheduled(plan, blanch.id).start == serveAt.addingTimeInterval(-minutes(5)))
        #expect(try scheduled(plan, boil.id).end == scheduled(plan, blanch.id).start)
        try expectDependenciesRespected(plan, steps)
    }

    @Test("a step nothing depends on ends at serveAt")
    func independentStepEndsAtServeAt() throws {
        let garnish = step(duration: 2, active: 2)
        let simmer = step(duration: 30, equipment: .burner)
        let serveAt = now.addingTimeInterval(minutes(45))

        let plan = try scheduler.plan(steps: [simmer, garnish], kitchen: kitchen, serveAt: serveAt, now: now)

        #expect(try scheduled(plan, garnish.id).end == serveAt)
        #expect(try scheduled(plan, simmer.id).end == serveAt)
    }

    @Test("steps come back ordered by start time, ties in input order")
    func outputOrder() throws {
        let a = step(duration: 10)
        let b = step(duration: 10)
        let c = step(duration: 5, dependsOn: [a.id, b.id])
        let plan = try scheduler.plan(steps: [c, b, a], kitchen: kitchen, serveAt: nil, now: now)

        #expect(plan.steps.map(\.stepID) == [b.id, a.id, c.id])
    }

    @Test("a step with equipment gets unit 0; a step without gets nil")
    func equipmentUnits() throws {
        let cook = step(duration: 40, equipment: .riceCooker, dependsOn: [wash.id])
        let plan = try scheduler.plan(steps: [wash, cook], kitchen: kitchen, serveAt: nil, now: now)

        #expect(try scheduled(plan, wash.id).equipmentUnit == nil)
        #expect(try scheduled(plan, cook.id).equipmentUnit == 0)
    }

    @Test("no steps gives an empty plan at serveAt, or at now")
    func emptyPlan() throws {
        let serveAt = now.addingTimeInterval(minutes(30))
        #expect(
            try scheduler.plan(steps: [], kitchen: kitchen, serveAt: serveAt, now: now)
                == Plan(steps: [], startAt: serveAt, serveAt: serveAt)
        )
        #expect(
            try scheduler.plan(steps: [], kitchen: kitchen, serveAt: nil, now: now)
                == Plan(steps: [], startAt: now, serveAt: now)
        )
    }

    @Test("invalid input throws the validator's first error before planning")
    func invalidInputThrows() {
        let a = UUID(), b = UUID()
        let steps = [step(a, duration: 5, dependsOn: [b]), step(b, duration: 5, dependsOn: [a])]
        #expect(throws: SchedulerError.cycle([a, b])) {
            try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: nil, now: now)
        }
    }

    @Test("the same input always gives the same plan")
    func deterministic() throws {
        let cook = step(duration: 40, equipment: .riceCooker, dependsOn: [wash.id])
        let first = try scheduler.plan(steps: [wash, cook], kitchen: kitchen, serveAt: nil, now: now)
        let second = try scheduler.plan(steps: [wash, cook], kitchen: kitchen, serveAt: nil, now: now)
        #expect(first == second)
    }
}

@Suite("MockScheduler")
struct MockSchedulerTests {
    @Test("returns its canned plan")
    func returnsPlan() throws {
        let canned = Plan(steps: [], startAt: now, serveAt: now)
        let mock = MockScheduler(result: .success(canned))
        #expect(try mock.plan(steps: [], kitchen: kitchen, serveAt: nil, now: now) == canned)
    }

    @Test("throws its canned error")
    func throwsError() {
        let id = UUID()
        let mock = MockScheduler(result: .failure(.invalidDuration(step: id)))
        #expect(throws: SchedulerError.invalidDuration(step: id)) {
            try mock.plan(steps: [], kitchen: kitchen, serveAt: nil, now: now)
        }
    }
}
