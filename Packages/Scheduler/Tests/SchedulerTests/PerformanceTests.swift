import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
private func at(_ m: Int) -> Date { now.addingTimeInterval(TimeInterval(m * 60)) }

/// Four dishes of 15 steps each, shaped like real recipes: two prep branches that
/// join, cooking on shared equipment, then finishing steps. One burner short of
/// comfortable, so hands and equipment clash often.
private func busyDinner() -> (steps: [SchedulerStep], kitchen: Kitchen) {
    let equipment: [EquipmentKind?] = [.burner, .oven, .burner, .riceCooker]
    var steps: [SchedulerStep] = []
    for dish in 0..<4 {
        let dishID = UUID()
        var dishSteps: [SchedulerStep] = []
        func add(_ duration: Int, _ active: Int, _ kind: EquipmentKind?, _ deps: [Int], hold: Int = 0) {
            dishSteps.append(SchedulerStep(
                id: UUID(), dishID: dishID, durationMin: duration, activeMin: active,
                equipment: kind, dependsOn: deps.map { dishSteps[$0].id }, canHoldMin: hold
            ))
        }
        // Prep: two branches of four steps each.
        add(4, 4, nil, [])          // 0
        add(6, 6, nil, [0])         // 1
        add(5, 5, nil, [1])         // 2
        add(20, 1, nil, [2])        // 3 marinate
        add(3, 3, nil, [])          // 4
        add(8, 8, nil, [4])         // 5
        add(2, 2, nil, [5])         // 6
        add(10, 0, nil, [6])        // 7 soak
        // Cook: join, then three steps on the dish's equipment.
        add(5, 5, nil, [3, 7])      // 8
        add(8, 6, equipment[dish], [8])       // 9
        add(25, 2, equipment[dish], [9])      // 10
        add(6, 6, .burner, [10])              // 11
        // Finish.
        add(5, 0, nil, [11])        // 12 rest
        add(3, 3, nil, [12])        // 13
        add(2, 2, nil, [13], hold: [0, 5, 10, 20][dish])  // 14 plate
        steps += dishSteps
    }
    return (steps, Kitchen(equipment: [.burner: 2, .oven: 1, .riceCooker: 1]))
}

/// The fastest of several runs, in milliseconds; the fastest is the least noisy measure.
private func fastestMilliseconds(runs: Int = 10, _ work: () throws -> Void) rethrows -> Double {
    let clock = ContinuousClock()
    var best = Duration.seconds(3600)
    for _ in 0..<runs {
        best = min(best, try clock.measure(work))
    }
    return Double(best.components.attoseconds) / 1e15 + Double(best.components.seconds) * 1000
}

@Suite("Performance: 4 dishes, 60 steps")
struct PerformanceTests {
    let scheduler = CookScheduler()
    let dinner = busyDinner()

    @Test("the test dinner is a valid 60-step plan")
    func dinnerIsValid() throws {
        #expect(dinner.steps.count == 60)
        let plan = try scheduler.plan(steps: dinner.steps, kitchen: dinner.kitchen, serveAt: at(240), now: now)
        try expectValid(plan, dinner.steps, dinner.kitchen)
    }

    @Test("plan takes under 50 ms")
    func planIsFast() throws {
        let ms = try fastestMilliseconds {
            _ = try scheduler.plan(steps: dinner.steps, kitchen: dinner.kitchen, serveAt: at(240), now: now)
        }
        print("plan, 60 steps: \(ms) ms")
        #expect(ms < 50)
    }

    @Test("replan after a step runs 7 minutes late takes under 50 ms")
    func replanIsFast() throws {
        let plan = try scheduler.plan(steps: dinner.steps, kitchen: dinner.kitchen, serveAt: at(240), now: now)
        // Midway through: the first dish's first cooking step finished 7 minutes late; everything
        // else planned to end by then finished on time, and what had started is running.
        // The late step is on its dish's critical path, so the serve time must move.
        let late = try placed(plan, dinner.steps[9])
        let current = late.end.addingTimeInterval(7 * 60)
        var finished: [UUID: Date] = [late.stepID: current], inProgress: [UUID: Date] = [:]
        // Steps downstream of the late one can't have started.
        var waiting: Set<UUID> = [late.stepID]
        for step in dinner.steps where step.dependsOn.contains(where: waiting.contains) {
            waiting.insert(step.id)  // input lists each dish's steps in dependency order
        }
        for step in plan.steps where !waiting.contains(step.stepID) && step.start < current {
            if step.end <= current { finished[step.stepID] = step.end } else { inProgress[step.stepID] = step.start }
        }
        let latest = current

        var replanned = plan
        let ms = try fastestMilliseconds {
            replanned = try scheduler.replan(
                plan, steps: dinner.steps, kitchen: dinner.kitchen,
                finished: finished, inProgress: inProgress, now: latest
            )
        }
        print("replan, 60 steps: \(ms) ms; serve time moved \(replanned.serveAt.timeIntervalSince(plan.serveAt) / 60) min")
        #expect(replanned.serveAt > plan.serveAt)
        #expect(ms < 50)
    }

    @Test("stress: every dish's first step is 30 minutes late and still running; replan takes under 50 ms")
    func replanStress() throws {
        let plan = try scheduler.plan(steps: dinner.steps, kitchen: dinner.kitchen, serveAt: at(240), now: now)
        var inProgress: [UUID: Date] = [:]
        for dish in 0..<4 {
            let first = try placed(plan, dinner.steps[dish * 15])
            inProgress[first.stepID] = first.start.addingTimeInterval(30 * 60)
        }
        let current = inProgress.values.reduce(now, max)

        var replanned = plan
        let ms = try fastestMilliseconds {
            replanned = try scheduler.replan(
                plan, steps: dinner.steps, kitchen: dinner.kitchen,
                finished: [:], inProgress: inProgress, now: current
            )
        }
        print("replan stress, 60 steps: \(ms) ms; serve time moved \(replanned.serveAt.timeIntervalSince(plan.serveAt) / 60) min")
        #expect(replanned.serveAt > plan.serveAt)
        #expect(ms < 50)
    }
}
