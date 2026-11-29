import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
private func minutes(_ m: Int) -> TimeInterval { TimeInterval(m * 60) }

private func step(
    _ dish: UUID = UUID(),
    duration: Int,
    active: Int = 0,
    equipment: EquipmentKind? = nil,
    dependsOn: [SchedulerStep] = []
) -> SchedulerStep {
    SchedulerStep(
        id: UUID(), dishID: dish, durationMin: duration, activeMin: active,
        equipment: equipment, dependsOn: dependsOn.map(\.id), canHoldMin: 0
    )
}

private func placed(_ plan: Plan, _ s: SchedulerStep) throws -> ScheduledStep {
    try #require(plan.steps.first { $0.stepID == s.id })
}

@Suite("Planning: shifting a plan that would start in the past")
struct PastStartShiftTests {
    let scheduler = CookScheduler()
    let kitchen = Kitchen(equipment: [.burner: 1, .riceCooker: 1])

    @Test("a serve time too soon moves the whole plan forward to start now")
    func tooSoonShiftsForward() throws {
        // 55 minutes of cooking, but dinner was asked for in 30.
        let wash = step(duration: 5, active: 5)
        let cook = step(duration: 40, equipment: .riceCooker, dependsOn: [wash])
        let rest = step(duration: 10, dependsOn: [cook])
        let requested = now.addingTimeInterval(minutes(30))

        let plan = try scheduler.plan(steps: [wash, cook, rest], kitchen: kitchen, serveAt: requested, now: now)

        #expect(plan.startAt == now)
        #expect(plan.serveAt == now.addingTimeInterval(minutes(55)))
        #expect(plan.serveAt > requested)
        #expect(try placed(plan, wash).start == now)
        #expect(try placed(plan, cook).start == now.addingTimeInterval(minutes(5)))
        #expect(try placed(plan, rest).end == plan.serveAt)
    }

    @Test("the shift keeps every gap and overlap of the original plan")
    func shiftPreservesShape() throws {
        let dishA = UUID(), dishB = UUID()
        let prep = step(dishA, duration: 15, active: 15)
        let simmer = step(dishA, duration: 30, equipment: .burner, dependsOn: [prep])
        let chop = step(dishB, duration: 10, active: 10)
        let fry = step(dishB, duration: 6, active: 6, equipment: .burner, dependsOn: [chop])
        let steps = [prep, simmer, chop, fry]
        let farAhead = now.addingTimeInterval(minutes(600))
        let tooSoon = now.addingTimeInterval(minutes(10))

        let reference = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: farAhead, now: now)
        let shifted = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: tooSoon, now: now)

        let offset = shifted.startAt.timeIntervalSince(reference.startAt)
        #expect(shifted.startAt == now)
        #expect(shifted.serveAt == reference.serveAt.addingTimeInterval(offset))
        #expect(shifted.steps == reference.steps.map { $0.shifted(by: offset) })
    }

    @Test("a serve time already in the past still gives a plan that starts now")
    func serveTimeInPast() throws {
        let fry = step(duration: 8, active: 8, equipment: .burner)
        let requested = now.addingTimeInterval(-minutes(20))

        let plan = try scheduler.plan(steps: [fry], kitchen: kitchen, serveAt: requested, now: now)

        #expect(plan.startAt == now)
        #expect(plan.serveAt == now.addingTimeInterval(minutes(8)))
    }

    @Test("a plan that starts exactly now is not moved")
    func startsExactlyNow() throws {
        let simmer = step(duration: 25, equipment: .burner)
        let requested = now.addingTimeInterval(minutes(25))

        let plan = try scheduler.plan(steps: [simmer], kitchen: kitchen, serveAt: requested, now: now)

        #expect(plan.startAt == now)
        #expect(plan.serveAt == requested)
    }

    @Test("a plan that starts in the future is not moved")
    func futureStartUntouched() throws {
        let simmer = step(duration: 25, equipment: .burner)
        let requested = now.addingTimeInterval(minutes(90))

        let plan = try scheduler.plan(steps: [simmer], kitchen: kitchen, serveAt: requested, now: now)

        #expect(plan.startAt == now.addingTimeInterval(minutes(65)))
        #expect(plan.serveAt == requested)
    }

    @Test("no steps and a serve time in the past gives an empty plan at now")
    func emptyPlanInPast() throws {
        let requested = now.addingTimeInterval(-minutes(5))

        let plan = try scheduler.plan(steps: [], kitchen: kitchen, serveAt: requested, now: now)

        #expect(plan == Plan(steps: [], startAt: now, serveAt: now))
    }
}
