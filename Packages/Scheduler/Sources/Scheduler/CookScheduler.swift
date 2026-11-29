import CookFlowCore
import Foundation

/// The production scheduler: a greedy list scheduler that plans backwards from
/// serve time, placing each step as late as its dependents and resources allow.
///
/// Resources:
/// - The cook's hands, capacity 1, held for a step's `activeMin` at the start of the step.
/// - Each equipment unit (`Kitchen` counts), held for the step's whole duration.
///   A hands-off step holds only its equipment, so the cook is free for another dish.
///
/// Order of placement, walking backwards: among steps whose dependents are all
/// placed, the one that may end latest goes first; ties go to the dish that can
/// wait least (lowest `canHoldMin`), then to input order. When hands or
/// equipment clash, the step being placed moves earlier.
///
/// A plan that would start before `now` is shifted forward as a whole, so it
/// starts at `now` and `Plan.serveAt` is later than the serve time asked for.
///
/// `replan` fixes finished and in-progress steps and plans the rest backwards
/// again toward the old serve time, moving that serve time later only as far as
/// needed for every remaining step to start at or after `now` and after the
/// fixed steps it depends on.
public struct CookScheduler: Scheduling {
    public init() {}

    public func plan(steps: [SchedulerStep], kitchen: Kitchen, serveAt: Date?, now: Date) throws -> Plan {
        try SchedulerValidator.validate(steps, kitchen: kitchen)

        // Plan backwards from an anchor: the serve time, or `now` when there is none.
        let anchor = serveAt ?? now
        var placed = placeBackwards(steps, kitchen: kitchen, endingAt: anchor)

        // If the plan would start before `now`, move all of it forward so it starts
        // at `now`; the reported serve time moves with it. A plan anchored at `now`
        // always starts at or before `now`, so start-now planning lands here too.
        let earliest = placed.map(\.start).min() ?? anchor
        let shift = max(0, now.timeIntervalSince(earliest))
        placed = placed.map { $0.shifted(by: shift) }

        let ordered = placed.sorted { $0.start < $1.start }  // stable: ties keep input order
        return Plan(
            steps: ordered,
            startAt: earliest.addingTimeInterval(shift),
            serveAt: anchor.addingTimeInterval(shift)
        )
    }

    /// Re-plans during cooking.
    ///
    /// - `finished`: step id → when it finished. The step keeps its old start and ends then.
    /// - `inProgress`: step id → when it really started. It keeps its equipment unit and
    ///   runs for its full duration, or until `now` if it is overdue.
    /// - Every other step is planned again. A step whose dependents were already started
    ///   (the cook skipped it) is planned like a last step; mark it finished to drop it.
    ///
    /// Ids not in `steps` are ignored; a step in both dictionaries counts as finished.
    public func replan(
        _ plan: Plan,
        steps: [SchedulerStep],
        kitchen: Kitchen,
        finished: [UUID: Date],
        inProgress: [UUID: Date],
        now: Date
    ) throws -> Plan {
        try SchedulerValidator.validate(steps, kitchen: kitchen)

        let previous = plan.steps.reduce(into: [UUID: ScheduledStep]()) { $0[$1.stepID] = $1 }
        var fixed: [Int: ScheduledStep] = [:]
        var running: [(index: Int, placement: ScheduledStep)] = []
        for (index, step) in steps.enumerated() {
            let old = previous[step.id]
            let unit = step.equipment == nil ? nil : (old?.equipmentUnit ?? 0)
            if let end = finished[step.id] {
                let start = min(old?.start ?? end, end)
                fixed[index] = ScheduledStep(stepID: step.id, start: start, end: end, equipmentUnit: unit)
            } else if let start = inProgress[step.id] {
                let end = max(start.addingTimeInterval(Self.seconds(step.durationMin)), now)
                let placement = ScheduledStep(stepID: step.id, start: start, end: end, equipmentUnit: unit)
                fixed[index] = placement
                running.append((index, placement))
            }
        }

        // A remaining step may start no earlier than now, nor before a fixed dependency ends.
        let indexByID = Dictionary(uniqueKeysWithValues: steps.enumerated().map { ($1.id, $0) })
        let earliestStart = steps.map { step in
            step.dependsOn.compactMap { indexByID[$0].flatMap { fixed[$0]?.end } }.reduce(now, max)
        }
        func place(_ target: Date) -> [ScheduledStep] {
            placeBackwards(steps, kitchen: kitchen, endingAt: target, fixed: fixed, running: running)
        }
        func onTime(_ placed: [ScheduledStep]) -> Bool {
            placed.indices.allSatisfy { fixed[$0] != nil || placed[$0].start >= earliestStart[$0] }
        }

        // Keep the old serve time if it still works. Otherwise search, to the second, for
        // the earliest later serve time that does. Ending everything after all fixed steps,
        // with room to do the rest one after another, always works, so it bounds the search.
        var target = plan.serveAt
        var placed = place(target)
        if !onTime(placed) {
            let fixedEnd = fixed.values.map(\.end).reduce(now, max)
            let remaining = steps.indices.filter { fixed[$0] == nil }.map { steps[$0].durationMin }.reduce(0, +)
            let bound = fixedEnd.addingTimeInterval(Self.seconds(remaining))
            var late = 0  // seconds after the old serve time known not to work
            var works = Int(bound.timeIntervalSince(target).rounded(.up))
            var worksPlaced = place(target.addingTimeInterval(TimeInterval(works)))
            while works - late > 1 {
                let mid = (late + works) / 2
                let attempt = place(target.addingTimeInterval(TimeInterval(mid)))
                if onTime(attempt) {
                    works = mid
                    worksPlaced = attempt
                } else {
                    late = mid
                }
            }
            target = target.addingTimeInterval(TimeInterval(works))
            placed = worksPlaced
        }

        let ordered = placed.sorted { $0.start < $1.start }  // stable: ties keep input order
        return Plan(
            steps: ordered,
            startAt: ordered.first?.start ?? target,
            serveAt: placed.map(\.end).reduce(target, max)
        )
    }

    // MARK: - Placement

    /// Places every step; the result is in input order. Input is validated, so ids
    /// are unique, dependencies exist, there are no cycles and equipment is available.
    ///
    /// `fixed` steps keep their placement and don't constrain the steps they depend on;
    /// `running` steps (also in `fixed`) hold the hands and equipment they use.
    private func placeBackwards(
        _ steps: [SchedulerStep],
        kitchen: Kitchen,
        endingAt anchor: Date,
        fixed: [Int: ScheduledStep] = [:],
        running: [(index: Int, placement: ScheduledStep)] = []
    ) -> [ScheduledStep] {
        let indexByID = Dictionary(uniqueKeysWithValues: steps.enumerated().map { ($1.id, $0) })
        let dependencies = steps.map { Set($0.dependsOn.compactMap { indexByID[$0] }) }
        var dependents = Array(repeating: [Int](), count: steps.count)
        for (index, deps) in dependencies.enumerated() {
            for dep in deps { dependents[dep].append(index) }
        }
        let holdByDish = dishHoldTimes(steps, dependents: dependents)

        // Only dependents still to be placed set a deadline; fixed ones already happened.
        let openDependents = dependents.map { $0.filter { fixed[$0] == nil } }
        var unplacedDependents = openDependents.map(\.count)
        var placed = steps.indices.map { fixed[$0] }
        var resources = Resources(kitchen: kitchen)
        for (index, p) in running {
            resources.book(steps[index], Slot(start: p.start, end: p.end, unit: p.equipmentUnit))
        }

        func latestEnd(_ index: Int) -> Date {
            openDependents[index].compactMap { placed[$0]?.start }.min() ?? anchor
        }
        // Ready = not placed and everything that needs it is placed. Pick the max by:
        // latest end, then lowest dish hold time, then earliest in input.
        func nextReady() -> Int? {
            steps.indices
                .filter { placed[$0] == nil && unplacedDependents[$0] == 0 }
                .max { lhs, rhs in
                    (latestEnd(lhs), -holdByDish[lhs], -lhs) < (latestEnd(rhs), -holdByDish[rhs], -rhs)
                }
        }

        while let index = nextReady() {
            let step = steps[index]
            let slot = resources.latestSlot(for: step, endingBy: latestEnd(index))
            resources.book(step, slot)
            placed[index] = ScheduledStep(
                stepID: step.id,
                start: slot.start,
                end: slot.end,
                equipmentUnit: slot.unit
            )
            for dep in dependencies[index] { unplacedDependents[dep] -= 1 }
        }
        return placed.compactMap { $0 }
    }

    /// For each step, its dish's hold time: the lowest `canHoldMin` among the
    /// dish's last steps (steps nothing depends on).
    private func dishHoldTimes(_ steps: [SchedulerStep], dependents: [[Int]]) -> [Int] {
        let lastSteps = steps.indices.filter { dependents[$0].isEmpty }.map { steps[$0] }
        // Every dish has a last step because the graph is acyclic.
        return steps.map { step in
            lastSteps.filter { $0.dishID == step.dishID }.map(\.canHoldMin).reduce(Int.max, min)
        }
    }

    static func seconds(_ minutes: Int) -> TimeInterval {
        TimeInterval(minutes) * 60
    }
}

// MARK: - Resources

/// A half-open time range `[start, end)`.
private struct Interval {
    let start: Date
    let end: Date

    func overlaps(_ start: Date, _ end: Date) -> Bool {
        self.start < end && start < self.end
    }
}

private struct Slot {
    let start: Date
    let end: Date
    let unit: Int?
}

/// What is already booked: the cook's hands and each equipment unit.
private struct Resources {
    let kitchen: Kitchen
    var hands: [Interval] = []
    var equipment: [(kind: EquipmentKind, unit: Int, interval: Interval)] = []

    init(kitchen: Kitchen) {
        self.kitchen = kitchen
    }

    /// The latest slot ending at or before `latestEnd` where the hands (for the
    /// hands-on part) and one unit of the step's equipment (for all of it) are free.
    ///
    /// Each pass either succeeds or moves `end` strictly earlier to the next
    /// boundary that could clear a clash; there are finitely many, so it terminates.
    func latestSlot(for step: SchedulerStep, endingBy latestEnd: Date) -> Slot {
        let duration = CookScheduler.seconds(step.durationMin)
        let active = CookScheduler.seconds(step.activeMin)
        var end = latestEnd

        while true {
            let start = end.addingTimeInterval(-duration)

            if active > 0 {
                let handsEnd = start.addingTimeInterval(active)
                let clash = hands.filter { $0.overlaps(start, handsEnd) }.map(\.start).min()
                if let clashStart = clash {
                    // Finish the hands-on part just before the clashing booking starts.
                    end = clashStart.addingTimeInterval(duration - active)
                    continue
                }
            }

            guard let kind = step.equipment else {
                return Slot(start: start, end: end, unit: nil)
            }

            // Validation guarantees at least one unit; max(_, 1) keeps the loop finite regardless.
            var freeingEnds: [Date] = []
            for unit in 0..<max(kitchen.count(of: kind), 1) {
                let clash = equipment
                    .filter { $0.kind == kind && $0.unit == unit && $0.interval.overlaps(start, end) }
                    .map(\.interval.start)
                    .min()
                guard let clashStart = clash else {
                    return Slot(start: start, end: end, unit: unit)
                }
                freeingEnds.append(clashStart)
            }
            // Every unit is busy: move to the latest end that frees some unit.
            end = freeingEnds.reduce(.distantPast, max)
        }
    }

    mutating func book(_ step: SchedulerStep, _ slot: Slot) {
        if step.activeMin > 0 {
            let handsEnd = slot.start.addingTimeInterval(CookScheduler.seconds(step.activeMin))
            hands.append(Interval(start: slot.start, end: handsEnd))
        }
        if let kind = step.equipment, let unit = slot.unit {
            equipment.append((kind, unit, Interval(start: slot.start, end: slot.end)))
        }
    }
}

extension ScheduledStep {
    func shifted(by interval: TimeInterval) -> ScheduledStep {
        ScheduledStep(
            stepID: stepID,
            start: start.addingTimeInterval(interval),
            end: end.addingTimeInterval(interval),
            equipmentUnit: equipmentUnit
        )
    }
}
