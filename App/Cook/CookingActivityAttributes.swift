import ActivityKit
import Foundation

/// The cooking Live Activity's data. Shared by the app (which starts and updates it)
/// and the widget extension (which draws it on the lock screen and Dynamic Island).
/// Figma: Screen/LiveActivity (lock screen) and Screen/LiveActivity (Dynamic Island).
struct CookingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        struct Next: Codable, Hashable, Sendable {
            var text: String
            var dishEmoji: String
            var start: Date
        }

        struct Running: Codable, Hashable, Sendable {
            var dishTitle: String
            var dishEmoji: String
            var endsAt: Date
        }

        var step: String
        var dishTitle: String
        var dishEmoji: String
        /// "Burner 1"; nil when the step needs no equipment.
        var equipment: String?
        /// The step timer runs from `timerStart` to `timerEnd`; pauses push both later.
        var timerStart: Date
        var timerEnd: Date
        /// Time left when paused; nil while the timer runs.
        var pausedRemaining: TimeInterval?
        var next: Next?
        /// The soonest hands-off step running in the background.
        var running: Running?

        var isPaused: Bool { pausedRemaining != nil }

        /// The timer as text while paused: "6:42" (never below 0:00, like the running timer).
        var pausedClock: String {
            let total = Int(max(0, pausedRemaining ?? 0).rounded(.down))
            return "\(total / 60):\(String(format: "%02d", total % 60))"
        }

        /// "Red-braised pork belly · Burner 1".
        var dishLine: String {
            [dishTitle, equipment].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// The cook session this activity follows.
    var sessionID: UUID
    /// The language the app is shown in, which the widget can't look up itself.
    var language = "en"

    var locale: Locale { Locale(identifier: "\(language)_\(Locale.current.region?.identifier ?? "US")") }
}
