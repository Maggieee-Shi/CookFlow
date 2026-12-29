import ActivityKit
import CookFlowCore
import Foundation
import SwiftUI
import UserNotifications

/// A local notification for a step timer running out.
struct StepAlert: Equatable, Sendable {
    let id: String
    let title: String
    let body: String
    let fireAt: Date
}

/// What cooking mode shows outside the app: the Live Activity and step-timer notifications.
struct CookingOutside: Equatable, Sendable {
    let state: CookingActivityAttributes.ContentState
    let alerts: [StepAlert]

    static let alertPrefix = "cookflow.step."

    /// Builds the Live Activity content and timer alerts from where the session is.
    /// Nil when there is nothing to show (not started, or finished).
    static func make(
        snapshot: CookingSnapshot,
        pausedAt: Date?,
        pausedSeconds: TimeInterval,
        now: Date
    ) -> CookingOutside? {
        guard !snapshot.isFinished else { return nil }
        let running = snapshot.running.sorted { $0.endsAt < $1.endsAt }
        let soonest = running.first.map {
            CookingActivityAttributes.ContentState.Running(dishTitle: $0.step.dishTitle, dishEmoji: $0.step.dishEmoji, endsAt: $0.endsAt)
        }
        let next = snapshot.upNext.first.map {
            CookingActivityAttributes.ContentState.Next(text: $0.text, dishEmoji: $0.dishEmoji, start: $0.plannedStart)
        }

        var alerts = running.map { item in
            StepAlert(
                id: alertPrefix + item.step.id.uuidString,
                title: String(localized: "\(item.step.dishEmoji) \(item.step.dishTitle) is done"),
                body: item.step.text,
                fireAt: item.endsAt
            )
        }

        let state: CookingActivityAttributes.ContentState
        if let current = snapshot.current, let started = snapshot.currentStartedAt {
            let pausedSoFar = pausedSeconds + (pausedAt.map { now.timeIntervalSince($0) } ?? 0)
            let start = started.addingTimeInterval(pausedSoFar)
            let end = start.addingTimeInterval(TimeInterval(current.durationMin * 60))
            state = .init(
                step: current.text, dishTitle: current.dishTitle, dishEmoji: current.dishEmoji,
                equipment: current.equipmentLabel, timerStart: start, timerEnd: end,
                // While paused, `end` keeps moving with `now`, so the time left stays frozen.
                pausedRemaining: pausedAt == nil ? nil : end.timeIntervalSince(now),
                next: next, running: soonest
            )
            if pausedAt == nil, end > now {
                alerts.append(StepAlert(
                    id: alertPrefix + current.id.uuidString,
                    title: String(localized: "\(current.dishEmoji) Time's up"),
                    body: current.text,
                    fireAt: end
                ))
            }
        } else if let waiting = running.first {
            // Every step has started; the cook is waiting on something in the background.
            state = .init(
                step: waiting.step.text, dishTitle: waiting.step.dishTitle, dishEmoji: waiting.step.dishEmoji,
                equipment: waiting.step.equipmentLabel, timerStart: waiting.endsAt.addingTimeInterval(-waiting.total),
                timerEnd: waiting.endsAt, pausedRemaining: nil, next: next,
                running: running.dropFirst().first.map { .init(dishTitle: $0.step.dishTitle, dishEmoji: $0.step.dishEmoji, endsAt: $0.endsAt) }
            )
        } else {
            return nil
        }
        return CookingOutside(state: state, alerts: alerts.sorted { $0.fireAt < $1.fireAt })
    }
}

/// Shows cooking outside the app. The live version drives ActivityKit and local
/// notifications; tests use `RecordingCookingAlerts`.
protocol CookingAlerts: Sendable {
    /// Asks once for permission to post step-timer notifications.
    func requestPermission() async
    /// Starts or updates the Live Activity and replaces the pending step alerts.
    func show(_ outside: CookingOutside, sessionID: UUID) async
    /// Ends the Live Activity and removes pending step alerts.
    func end(sessionID: UUID) async
}

extension CookingAlerts {
    /// Ends what meals that were just stopped still show outside the app.
    func end(_ stopped: [UUID]) {
        guard !stopped.isEmpty else { return }
        Task { for id in stopped { await end(sessionID: id) } }
    }
}

extension EnvironmentValues {
    @Entry var cookingAlerts: any CookingAlerts = LiveCookingAlerts()
}

/// ActivityKit + UserNotifications.
struct LiveCookingAlerts: CookingAlerts {
    func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func show(_ outside: CookingOutside, sessionID: UUID) async {
        let content = ActivityContent(state: outside.state, staleDate: nil)
        if let activity = Activity<CookingActivityAttributes>.activities.first(where: { $0.attributes.sessionID == sessionID }) {
            await activity.update(content)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            // End any activity left from another meal before starting this one.
            for old in Activity<CookingActivityAttributes>.activities {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            _ = try? Activity.request(attributes: CookingActivityAttributes(sessionID: sessionID, language: AppLanguage.current.rawValue), content: content)
        }
        await replaceAlerts(with: outside.alerts)
    }

    func end(sessionID: UUID) async {
        for activity in Activity<CookingActivityAttributes>.activities where activity.attributes.sessionID == sessionID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        await replaceAlerts(with: [])
    }

    private func replaceAlerts(with alerts: [StepAlert]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(CookingOutside.alertPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let seconds = max(1, alert.fireAt.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
        }
    }
}

/// Records what cooking mode asked to show; for tests and previews.
actor RecordingCookingAlerts: CookingAlerts {
    private(set) var permissionRequests = 0
    private(set) var shown: [CookingOutside] = []
    private(set) var ended: [UUID] = []

    func requestPermission() async { permissionRequests += 1 }
    func show(_ outside: CookingOutside, sessionID: UUID) async { shown.append(outside) }
    func end(sessionID: UUID) async { ended.append(sessionID) }
}
