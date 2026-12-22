import CookFlowCore
import Foundation
import Scheduler

extension Recipe {
    /// The recipe's steps as scheduler input. The dish id is the recipe id.
    /// `adjusted`: step id → minutes the cook added to or took off a step's timer.
    func schedulerSteps(adjusted: [UUID: Int] = [:]) -> [SchedulerStep] {
        orderedSteps.map { step in
            let time = StepTime(step, adjustedBy: adjusted[step.id] ?? 0)
            return SchedulerStep(
                id: step.id,
                dishID: id,
                durationMin: time.durationMin,
                activeMin: time.activeMin,
                equipment: step.equipment,
                dependsOn: (step.dependsOn ?? []).map(\.id),
                canHoldMin: step.canHoldMin
            )
        }
    }

    /// Minutes from the first step to the last when one cook makes only this dish,
    /// with one of each piece of equipment it needs. Nil when it has no steps or its
    /// steps can't be planned (for example a dependency cycle).
    func totalMinutes(using scheduler: any Scheduling = CookScheduler()) -> Int? {
        let steps = schedulerSteps()
        guard !steps.isEmpty else { return nil }
        var equipment: [EquipmentKind: Int] = [:]
        for kind in steps.compactMap(\.equipment) { equipment[kind] = 1 }
        let start = Date(timeIntervalSinceReferenceDate: 0)
        guard let plan = try? scheduler.plan(steps: steps, kitchen: Kitchen(equipment: equipment), serveAt: nil, now: start) else {
            return nil
        }
        return Int((plan.serveAt.timeIntervalSince(plan.startAt) / 60).rounded())
    }
}

/// A step's minutes after the cook changed its timer. A fully hands-on step stays
/// fully hands-on; otherwise only the hands-off part grows or shrinks.
struct StepTime: Equatable {
    let durationMin: Int
    let activeMin: Int

    init(_ step: Step, adjustedBy minutes: Int) {
        durationMin = minutes == 0 ? step.durationMin : max(1, step.durationMin + minutes)
        activeMin = step.activeMin >= step.durationMin ? durationMin : min(step.activeMin, durationMin)
    }
}

extension CookSession {
    /// Step id → minutes added or taken off while cooking.
    var adjustedMinutes: [UUID: Int] {
        Dictionary(progress.compactMap { p in p.adjustedMinutes.map { (p.stepID, $0) } }, uniquingKeysWith: { _, last in last })
    }
}
