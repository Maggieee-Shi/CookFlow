import CookFlowCore
import Foundation
import Scheduler

extension Recipe {
    /// The recipe's steps as scheduler input. The dish id is the recipe id.
    func schedulerSteps() -> [SchedulerStep] {
        orderedSteps.map { step in
            SchedulerStep(
                id: step.id,
                dishID: id,
                durationMin: step.durationMin,
                activeMin: step.activeMin,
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
