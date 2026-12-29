import CookFlowCore
import Foundation
import Scheduler

extension Recipe {
    /// Steps for hours or a day before cooking. None if that would be the whole recipe.
    var aheadSteps: [Step] {
        let steps = orderedSteps, ahead = steps.filter(\.isAhead)
        return ahead.count == steps.count ? [] : ahead
    }

    /// The recipe's steps as scheduler input. The dish id is the recipe id.
    /// `adjusted`: step id → minutes the cook added to or took off a step's timer.
    /// `ahead`: what the cook decided about do-ahead steps. Those are left out, unless
    /// the quick version is done on the day.
    func schedulerSteps(adjusted: [UUID: Int] = [:], ahead: [UUID: AheadChoice.Decision] = [:]) -> [SchedulerStep] {
        let left = Set(aheadSteps.filter { ahead[$0.id] != .quick }.map(\.id))
        let onTheDay = orderedSteps.filter { !left.contains($0.id) }
        let kept = Set(onTheDay.map(\.id))
        return onTheDay.map { step in
            let time = StepTime(step, adjustedBy: adjusted[step.id] ?? 0)
            return SchedulerStep(
                id: step.id,
                dishID: id,
                durationMin: time.durationMin,
                activeMin: time.activeMin,
                equipment: step.equipment,
                dependsOn: (step.dependsOn ?? []).map(\.id).filter(kept.contains),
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
        // An ahead step is only ever cooked in its quick version.
        let base = step.isAhead && step.quickMinutes > 0 ? step.quickMinutes : step.durationMin
        durationMin = minutes == 0 ? base : max(1, base + minutes)
        activeMin = step.activeMin >= step.durationMin ? durationMin : min(step.activeMin, durationMin)
    }
}

extension CookSession {
    /// Step id → minutes added or taken off while cooking.
    var adjustedMinutes: [UUID: Int] {
        Dictionary(progress.compactMap { p in p.adjustedMinutes.map { (p.stepID, $0) } }, uniquingKeysWith: { _, last in last })
    }

    /// Step id → what the cook decided about it.
    var aheadDecisions: [UUID: AheadChoice.Decision] {
        Dictionary(aheadChoices.map { ($0.stepID, $0.decision) }, uniquingKeysWith: { _, last in last })
    }

    func decide(_ decision: AheadChoice.Decision, for stepID: UUID) {
        aheadChoices.removeAll { $0.stepID == stepID }
        aheadChoices.append(AheadChoice(stepID: stepID, decision: decision))
    }
}
