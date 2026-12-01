import AppIntents
import CookFlowCore
import Foundation
import SwiftData

/// "Hey Siri, next step in CookFlow": finishes the current step of tonight's meal and
/// starts the next one, the same as tapping "Done, next step" in cooking mode.
struct NextStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Next step"
    static let description = IntentDescription("Finishes the current cooking step and starts the next one.")
    static let openAppWhenRun = false

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = await Self.advance(context: container.mainContext, alerts: LiveCookingAlerts())
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }

    /// Moves tonight's cooking session on by one step and says what is next.
    @MainActor
    static func advance(context: ModelContext, alerts: (any CookingAlerts)?, now: Date = Date()) async -> String {
        let sessions = (try? context.fetch(FetchDescriptor<CookSession>())) ?? []
        guard let session = Tonight.session(in: sessions, now: now), session.status == .cooking else {
            return "Nothing is cooking right now. Open CookFlow and start cooking first."
        }
        let model = CookingViewModel()
        model.alerts = alerts
        model.next(session, context: context, now: now)
        await model.outsideTask?.value
        return reply(for: CookingSnapshot(session: session, now: now), status: session.status)
    }

    @MainActor
    static func reply(for snapshot: CookingSnapshot, status: CookSessionStatus) -> String {
        if status == .finished || snapshot.isFinished {
            return "That was the last step. Dinner is served!"
        }
        if let current = snapshot.current {
            return "Next, \(current.dishTitle): \(current.text)"
        }
        if let waiting = snapshot.running.min(by: { $0.endsAt < $1.endsAt }) {
            let time = waiting.endsAt.formatted(date: .omitted, time: .shortened)
            return "Every step is going. \(waiting.step.dishTitle) is done at \(time)."
        }
        return "That was the last step. Dinner is served!"
    }
}

/// Siri and Shortcuts phrases.
struct CookFlowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextStepIntent(),
            phrases: [
                "Next step in \(.applicationName)",
                "\(.applicationName) next step",
                "Done with this step in \(.applicationName)",
            ],
            shortTitle: "Next step",
            systemImageName: "forward.fill"
        )
    }
}
