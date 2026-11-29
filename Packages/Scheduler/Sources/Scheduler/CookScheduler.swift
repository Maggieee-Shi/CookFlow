import Foundation

/// The production scheduler: plans backwards from serve time so every step
/// finishes as late as its dependents allow (as late as possible).
///
/// Task 1.2 scope: dependencies only. Cook's hands and equipment capacity are
/// added in task 1.3; shifting a plan that would start in the past, in 1.4.
public struct CookScheduler: Scheduling {
    public init() {}

    public func plan(steps: [SchedulerStep], kitchen: Kitchen, serveAt: Date?, now: Date) throws -> Plan {
        try SchedulerValidator.validate(steps, kitchen: kitchen)

        // Plan backwards from an anchor; with no serve time, anchor at `now`
        // and shift the result so the first step starts at `now`.
        let anchor = serveAt ?? now
        var placed = placeBackwards(steps, endingAt: anchor)

        if serveAt == nil, let earliest = placed.map(\.start).min() {
            let shift = now.timeIntervalSince(earliest)
            placed = placed.map { $0.shifted(by: shift) }
        }

        let ordered = order(placed, inputOrder: steps)
        let startAt = ordered.first?.start ?? anchor
        let servedAt = serveAt ?? ordered.map(\.end).max() ?? now
        return Plan(steps: ordered, startAt: startAt, serveAt: servedAt)
    }

    // MARK: - Private

    /// Each step ends when its earliest dependent starts; steps nothing depends on end at `anchor`.
    /// Input is validated, so the dependency graph is acyclic and complete.
    private func placeBackwards(_ steps: [SchedulerStep], endingAt anchor: Date) -> [ScheduledStep] {
        var dependents: [UUID: [UUID]] = [:]
        for step in steps {
            for dependency in Set(step.dependsOn) {
                dependents[dependency, default: []].append(step.id)
            }
        }

        var startByID: [UUID: Date] = [:]
        var result: [ScheduledStep] = []
        for step in topologicalOrder(steps).reversed() {
            let end = dependents[step.id, default: []]
                .compactMap { startByID[$0] }
                .min() ?? anchor
            let start = end.addingTimeInterval(-Self.seconds(step.durationMin))
            startByID[step.id] = start
            result.append(
                ScheduledStep(
                    stepID: step.id,
                    start: start,
                    end: end,
                    equipmentUnit: step.equipment == nil ? nil : 0
                )
            )
        }
        return result
    }

    /// Kahn's algorithm, taking ready steps in input order so the result is deterministic.
    private func topologicalOrder(_ steps: [SchedulerStep]) -> [SchedulerStep] {
        var remaining = Dictionary(uniqueKeysWithValues: steps.map { ($0.id, Set($0.dependsOn).count) })
        var done: Set<UUID> = []
        var ordered: [SchedulerStep] = []

        while ordered.count < steps.count {
            let ready = steps.filter { !done.contains($0.id) && remaining[$0.id] == 0 }
            for step in ready {
                done.insert(step.id)
                ordered.append(step)
            }
            for step in steps where !done.contains(step.id) {
                remaining[step.id] = Set(step.dependsOn).subtracting(done).count
            }
        }
        return ordered
    }

    /// By start time, then by position in the input (`sorted` is stable).
    private func order(_ placed: [ScheduledStep], inputOrder steps: [SchedulerStep]) -> [ScheduledStep] {
        let placedByID = Dictionary(uniqueKeysWithValues: placed.map { ($0.stepID, $0) })
        return steps
            .compactMap { placedByID[$0.id] }
            .sorted { $0.start < $1.start }
    }

    static func seconds(_ minutes: Int) -> TimeInterval {
        TimeInterval(minutes) * 60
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
