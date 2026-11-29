import Foundation

/// Builds a cooking timeline. The UI codes against this protocol so previews
/// and tests can use `MockScheduler`.
///
/// `replan(_:finished:inProgress:now:)` from the spec is added in task 1.5.
public protocol Scheduling: Sendable {
    /// Plans `steps` to finish at `serveAt`, or to start at `now` when `serveAt` is nil.
    /// If finishing at `serveAt` would mean starting before `now`, the plan starts at
    /// `now` instead and `Plan.serveAt` reports the later serve time.
    /// Throws the first `SchedulerError` if the input is invalid.
    func plan(steps: [SchedulerStep], kitchen: Kitchen, serveAt: Date?, now: Date) throws -> Plan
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
}
