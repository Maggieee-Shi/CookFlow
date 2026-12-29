import CookFlowCore
import Foundation
import Scheduler
import SwiftData

/// Re-plans a cooking session from what really happened, so the remaining steps
/// and the serve time on screen follow the cook when a step runs late (or early).
@MainActor
struct CookingReplanner {
    var scheduler: any Scheduling = CookScheduler()

    /// Re-runs the scheduler with finished and started steps fixed, and saves the new
    /// plan into `session.plan`. Keeps the old plan if the recipes can't be planned.
    /// `aimingFor`: a serve time to go back to if it works again, after time was taken
    /// off a step. Without it the plan never moves earlier than it already is.
    func replan(_ session: CookSession, kitchen: Kitchen, aimingFor target: Date? = nil, now: Date) {
        let adjusted = session.adjustedMinutes
        let steps = (session.recipes ?? []).flatMap { $0.schedulerSteps(adjusted: adjusted, ahead: session.aheadDecisions) }
        guard !steps.isEmpty, var old = Self.plan(from: session.plan) else { return }
        if let target { old = Plan(steps: old.steps, startAt: old.startAt, serveAt: min(target, old.serveAt)) }
        guard let new = try? scheduler.replan(
            old, steps: steps, kitchen: kitchen,
            finished: session.finished, inProgress: session.inProgress, now: now
        ) else { return }
        session.plan = new.steps.map {
            PlannedStep(stepID: $0.stepID, start: $0.start, end: $0.end, equipmentUnit: $0.equipmentUnit)
        }
    }

    /// The serve time the cook started out with: the time they asked for, or, for
    /// "start now", when the meal would be ready had every step taken its planned time.
    func originalServeAt(_ session: CookSession, kitchen: Kitchen) -> Date? {
        if let target = session.targetServeAt { return target }
        guard let firstStart = session.progress.compactMap(\.startedAt).min() else { return nil }
        let steps = (session.recipes ?? []).flatMap { $0.schedulerSteps(ahead: session.aheadDecisions) }
        return (try? scheduler.plan(steps: steps, kitchen: kitchen, serveAt: nil, now: firstStart))?.serveAt
    }

    /// The user's kitchen, as the Kitchen screen saved it.
    static func kitchen(in context: ModelContext) -> Kitchen {
        KitchenSetup.kitchen(from: (try? context.fetch(FetchDescriptor<Equipment>())) ?? [])
    }

    static func plan(from planned: [PlannedStep]) -> Plan? {
        guard let start = planned.map(\.start).min(), let end = planned.map(\.end).max() else { return nil }
        let steps = planned.map { ScheduledStep(stepID: $0.stepID, start: $0.start, end: $0.end, equipmentUnit: $0.equipmentUnit) }
        return Plan(steps: steps, startAt: start, serveAt: end)
    }
}
