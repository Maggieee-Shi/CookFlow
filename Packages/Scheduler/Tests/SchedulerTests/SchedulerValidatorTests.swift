import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

// MARK: - Fixtures

private let dishA = UUID()
private let dishB = UUID()

private func step(
    _ id: UUID = UUID(),
    dish: UUID = dishA,
    duration: Int = 10,
    active: Int = 5,
    equipment: EquipmentKind? = nil,
    dependsOn: [UUID] = [],
    canHold: Int = 0
) -> SchedulerStep {
    SchedulerStep(
        id: id,
        dishID: dish,
        durationMin: duration,
        activeMin: active,
        equipment: equipment,
        dependsOn: dependsOn,
        canHoldMin: canHold
    )
}

private let fullKitchen = Kitchen(equipment: [.burner: 2, .riceCooker: 1, .oven: 1])

// MARK: - Valid input

@Suite("Validation: valid input")
struct ValidInputTests {
    @Test("a linear recipe with equipment the kitchen has is valid")
    func linearRecipeIsValid() throws {
        let wash = step(duration: 5, active: 5)
        let cook = step(duration: 40, active: 0, equipment: .riceCooker, dependsOn: [wash.id], canHold: 20)
        let steps = [wash, cook]

        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen).isEmpty)
        try SchedulerValidator.validate(steps, kitchen: fullKitchen)
    }

    @Test("no steps is valid")
    func emptyIsValid() {
        #expect(SchedulerValidator.problems(in: [], kitchen: Kitchen(equipment: [:])).isEmpty)
    }

    @Test("activeMin equal to durationMin is allowed (fully hands-on)")
    func activeEqualsDuration() {
        let s = step(duration: 8, active: 8)
        #expect(SchedulerValidator.problems(in: [s], kitchen: fullKitchen).isEmpty)
    }

    @Test("activeMin of zero is allowed (fully hands-off)")
    func zeroActive() {
        let s = step(duration: 30, active: 0, equipment: .oven)
        #expect(SchedulerValidator.problems(in: [s], kitchen: fullKitchen).isEmpty)
    }

    @Test("a step with no equipment needs nothing from the kitchen")
    func noEquipment() {
        let s = step(equipment: nil)
        #expect(SchedulerValidator.problems(in: [s], kitchen: Kitchen(equipment: [:])).isEmpty)
    }

    @Test("dependencies across dishes are allowed")
    func crossDishDependency() {
        let sauce = step(dish: dishA)
        let assemble = step(dish: dishB, dependsOn: [sauce.id])
        #expect(SchedulerValidator.problems(in: [sauce, assemble], kitchen: fullKitchen).isEmpty)
    }

    @Test("a diamond (two paths to one step) is not a cycle")
    func diamondIsNotCycle() {
        let a = step()
        let b = step(dependsOn: [a.id])
        let c = step(dependsOn: [a.id])
        let d = step(dependsOn: [b.id, c.id])
        #expect(SchedulerValidator.problems(in: [a, b, c, d], kitchen: fullKitchen).isEmpty)
    }

    @Test("listing the same dependency twice is harmless")
    func repeatedDependency() {
        let a = step()
        let b = step(dependsOn: [a.id, a.id])
        #expect(SchedulerValidator.problems(in: [a, b], kitchen: fullKitchen).isEmpty)
    }
}

// MARK: - Duplicate step IDs

@Suite("Validation: duplicate step")
struct DuplicateStepTests {
    @Test("two steps with the same id are reported once")
    func duplicateID() {
        let id = UUID()
        let steps = [step(id), step(id), step(id)]
        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [.duplicateStep(id)])
    }
}

// MARK: - Missing dependencies

@Suite("Validation: missing dependency")
struct MissingDependencyTests {
    @Test("a dependency that is not in the step list is reported with both ids")
    func missingDependency() {
        let ghost = UUID()
        let s = step(dependsOn: [ghost])
        #expect(
            SchedulerValidator.problems(in: [s], kitchen: fullKitchen)
                == [.missingDependency(step: s.id, missing: ghost)]
        )
    }

    @Test("each missing dependency is reported, in order")
    func severalMissing() {
        let ghost1 = UUID(), ghost2 = UUID()
        let real = step()
        let s = step(dependsOn: [ghost1, real.id, ghost2])
        #expect(
            SchedulerValidator.problems(in: [real, s], kitchen: fullKitchen) == [
                .missingDependency(step: s.id, missing: ghost1),
                .missingDependency(step: s.id, missing: ghost2),
            ]
        )
    }
}

// MARK: - Durations

@Suite("Validation: invalid duration")
struct InvalidDurationTests {
    @Test(
        "bad timing values are rejected",
        arguments: [
            (duration: 10, active: 11, canHold: 0),  // activeMin > durationMin
            (duration: 10, active: -1, canHold: 0),  // negative hands-on time
            (duration: 0, active: 0, canHold: 0),    // zero-length step
            (duration: -5, active: 0, canHold: 0),   // negative duration
            (duration: 10, active: 5, canHold: -1),  // negative hold time
        ]
    )
    func badTiming(duration: Int, active: Int, canHold: Int) {
        let s = step(duration: duration, active: active, canHold: canHold)
        #expect(SchedulerValidator.problems(in: [s], kitchen: fullKitchen) == [.invalidDuration(step: s.id)])
    }
}

// MARK: - Equipment

@Suite("Validation: impossible equipment")
struct ImpossibleEquipmentTests {
    @Test("equipment the kitchen does not list is impossible")
    func missingKind() {
        let s = step(equipment: .steamer)
        #expect(
            SchedulerValidator.problems(in: [s], kitchen: fullKitchen)
                == [.impossibleEquipment(step: s.id, kind: .steamer)]
        )
    }

    @Test("equipment listed with a count of zero is impossible")
    func zeroCount() {
        let s = step(equipment: .oven)
        let kitchen = Kitchen(equipment: [.oven: 0])
        #expect(
            SchedulerValidator.problems(in: [s], kitchen: kitchen)
                == [.impossibleEquipment(step: s.id, kind: .oven)]
        )
    }
}

// MARK: - Cycles

@Suite("Validation: cycle")
struct CycleTests {
    @Test("a step that depends on itself is a cycle")
    func selfDependency() {
        let id = UUID()
        let s = step(id, dependsOn: [id])
        #expect(SchedulerValidator.problems(in: [s], kitchen: fullKitchen) == [.cycle([id])])
    }

    @Test("two steps that depend on each other form a cycle")
    func twoStepCycle() {
        let a = UUID(), b = UUID()
        let steps = [step(a, dependsOn: [b]), step(b, dependsOn: [a])]
        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [.cycle([a, b])])
    }

    @Test("a cycle across dishes lists only its members, in input order")
    func threeStepCycleAcrossDishes() {
        let a = UUID(), b = UUID(), c = UUID()
        let outside = step(dish: dishA)
        let steps = [
            outside,
            step(c, dish: dishB, dependsOn: [b]),
            step(a, dish: dishA, dependsOn: [c, outside.id]),
            step(b, dish: dishA, dependsOn: [a]),
        ]
        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [.cycle([c, a, b])])
    }

    @Test("two separate cycles are each reported once")
    func twoSeparateCycles() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let steps = [
            step(a, dependsOn: [b]), step(b, dependsOn: [a]),
            step(c, dependsOn: [d]), step(d, dependsOn: [c]),
        ]
        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [.cycle([a, b]), .cycle([c, d])])
    }

    @Test("a step downstream of a cycle is not part of it")
    func downstreamNotInCycle() {
        let a = UUID(), b = UUID()
        let after = step(dependsOn: [b])
        let steps = [step(a, dependsOn: [b]), step(b, dependsOn: [a]), after]
        #expect(SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [.cycle([a, b])])
    }
}

// MARK: - Several problems, validate(), stepIDs

@Suite("Validation: reporting")
struct ReportingTests {
    @Test("all problems are reported: per step in input order, then cycles")
    func allProblemsInOrder() {
        let ghost = UUID()
        let a = UUID(), b = UUID()
        let bad = step(duration: 5, active: 9, equipment: .steamer, dependsOn: [ghost])
        let steps = [bad, step(a, dependsOn: [b]), step(b, dependsOn: [a])]

        #expect(
            SchedulerValidator.problems(in: steps, kitchen: fullKitchen) == [
                .missingDependency(step: bad.id, missing: ghost),
                .invalidDuration(step: bad.id),
                .impossibleEquipment(step: bad.id, kind: .steamer),
                .cycle([a, b]),
            ]
        )
    }

    @Test("validate throws the first problem")
    func validateThrowsFirst() {
        let ghost = UUID()
        let s = step(duration: 5, active: 9, dependsOn: [ghost])
        #expect(throws: SchedulerError.missingDependency(step: s.id, missing: ghost)) {
            try SchedulerValidator.validate([s], kitchen: fullKitchen)
        }
    }

    @Test("stepIDs names the steps the editor should highlight")
    func stepIDs() {
        let a = UUID(), b = UUID()
        #expect(SchedulerError.duplicateStep(a).stepIDs == [a])
        #expect(SchedulerError.missingDependency(step: a, missing: b).stepIDs == [a])
        #expect(SchedulerError.invalidDuration(step: a).stepIDs == [a])
        #expect(SchedulerError.impossibleEquipment(step: a, kind: .wok).stepIDs == [a])
        #expect(SchedulerError.cycle([a, b]).stepIDs == [a, b])
    }
}
