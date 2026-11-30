import CookFlowCore
import Foundation

/// Which cook session is "tonight". Every screen (Recipes card, recipe detail,
/// Plan, Cook) asks here so they always agree.
enum Tonight {
    /// How long after its timeline ends a meal still counts as cooking, in case the
    /// cook never taps Done.
    static let cookingGrace: TimeInterval = 3 * 3600

    /// The newest session that is planned, or cooking and not long finished.
    static func session(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        sessions.filter { isActive($0, now: now) }.max { $0.createdAt < $1.createdAt }
    }

    static func isActive(_ session: CookSession, now: Date) -> Bool {
        switch session.status {
        case .planned:
            true
        case .cooking:
            (session.plan.map(\.end).max() ?? session.createdAt).addingTimeInterval(cookingGrace) > now
        case .finished, .abandoned:
            false
        }
    }

    /// The plan new dishes go into: tonight's, unless it's already cooking (then a
    /// new plan is started).
    static func editablePlan(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        guard let session = session(in: sessions, now: now), session.status == .planned else { return nil }
        return session
    }
}
