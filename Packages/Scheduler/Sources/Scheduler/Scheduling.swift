import Foundation

/// Builds a cooking timeline. The UI codes against this protocol so previews
/// and tests can use `MockScheduler`.
public protocol Scheduling: Sendable {
    /// Plans `steps` to finish at `serveAt`, or to start at `now` when `serveAt` is nil.
    /// If finishing at `serveAt` would mean starting before `now`, the plan starts at
    /// `now` instead and `Plan.serveAt` reports the later serve time.
    /// Throws the first `SchedulerError` if the input is invalid.
    func plan(steps: [SchedulerStep], kitchen: Kitchen, serveAt: Date?, now: Date) throws -> Plan

    /// Re-plans during cooking: `finished` (id → end) and `inProgress` (id → start)
    /// steps stay fixed; the rest are planned again so none starts before `now`.
    /// `Plan.serveAt` moves later only if the old serve time no longer works.
    /// Throws the first `SchedulerError` if `steps` are invalid.
    func replan(
        _ plan: Plan,
        steps: [SchedulerStep],
        kitchen: Kitchen,
        finished: [UUID: Date],
        inProgress: [UUID: Date],
        now: Date
    ) throws -> Plan
}

/// A scheduler that returns a fixed result, for SwiftUI previews and view-model tests.
public struct MockScheduler: Scheduling {
    public var result: Result<Plan, SchedulerError>

    public init(result: Result<Plan, SchedulerError>) {
        self.result = result
    }

    public func plan(steps: [SchedulerStep], kitchen: Kitchen, serveAt: Date?, now: Date) throws -> Plan {
        try result.get()
    }

    public func replan(
        _ plan: Plan,
        steps: [SchedulerStep],
        kitchen: Kitchen,
        finished: [UUID: Date],
        inProgress: [UUID: Date],
        now: Date
    ) throws -> Plan {
        try result.get()
    }
}
