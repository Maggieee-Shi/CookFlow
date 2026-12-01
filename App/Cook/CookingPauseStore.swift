import CookFlowCore
import Foundation

/// A paused step timer: when the pause began (nil while running) and the paused time
/// already taken off the current step.
struct CookingPause: Codable, Equatable, Sendable {
    var pausedAt: Date?
    var pausedSeconds: TimeInterval
}

/// Keeps the step timer's pause on this device, so it survives the app being killed.
/// It is per device on purpose: a pause belongs to the phone in the kitchen.
struct CookingPauseStore: @unchecked Sendable {
    // UserDefaults is thread-safe; it just isn't marked Sendable.
    let defaults: UserDefaults

    static let standard = CookingPauseStore(defaults: .standard)
    static let keyPrefix = "cookflow.pause."

    func load(_ sessionID: UUID) -> CookingPause? {
        guard let data = defaults.data(forKey: Self.keyPrefix + sessionID.uuidString) else { return nil }
        return try? JSONDecoder().decode(CookingPause.self, from: data)
    }

    /// Saves the pause; a running timer with nothing paused is removed.
    func save(_ pause: CookingPause, for sessionID: UUID) {
        let key = Self.keyPrefix + sessionID.uuidString
        if pause.pausedAt == nil, pause.pausedSeconds == 0 {
            defaults.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(pause) {
            defaults.set(data, forKey: key)
        }
    }
}

/// Which meal to put back on screen when the app opens: tonight's, if it is mid-cook.
enum CookingResume {
    @MainActor
    static func session(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        guard let session = Tonight.session(in: sessions, now: now), session.status == .cooking else { return nil }
        return session
    }
}
