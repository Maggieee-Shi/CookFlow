import AppIntents
import CookFlowCore
import OSLog
import SwiftData

// Siri and Shortcuts while cooking. None of them opens the app, so they work with the
// phone locked. Siri phrases have to include the app's name.

/// "Hey Siri, I'm done in CookFlow": the same as tapping "Done, next step".
struct StepDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Done with this step"
    static let description = IntentDescription("Finishes the current cooking step and starts the next one.")
    static let openAppWhenRun = false
    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await answer(.done, container))
    }
}

/// "Hey Siri, what's next in CookFlow": reads the next step without moving on.
struct WhatsNextIntent: AppIntent {
    static let title: LocalizedStringResource = "What's next"
    static let description = IntentDescription("Reads the next cooking step. The current step keeps going.")
    static let openAppWhenRun = false
    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await answer(.whatsNext, container))
    }
}

struct RepeatStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Repeat this step"
    static let description = IntentDescription("Reads the current cooking step again.")
    static let openAppWhenRun = false
    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await answer(.repeatStep, container))
    }
}

struct TimeLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Time left"
    static let description = IntentDescription("Says how long is left on every cooking timer.")
    static let openAppWhenRun = false
    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await answer(.timeLeft, container))
    }
}

struct AddMinutesIntent: AppIntent {
    static let title: LocalizedStringResource = "Add minutes"
    static let description = IntentDescription("Adds time to the current cooking step.")
    static let openAppWhenRun = false
    @Parameter(title: "Minutes", default: 5, inclusiveRange: (1, 60))
    var minutes: Int
    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await answer(.addMinutes(minutes), container))
    }
}

@MainActor
private func answer(_ command: CookingCommand, _ container: ModelContainer) async -> IntentDialog {
    let reply = await CookingCommandRunner.run(command, context: container.mainContext, alerts: LiveCookingAlerts())
    // Shows in Console that Siri reached the app; the reply itself stays private.
    Logger(subsystem: "app.cookflow.CookFlow", category: "Siri").notice("Ran \(String(describing: command), privacy: .public)")
    return IntentDialog(stringLiteral: reply)
}

/// Siri and Shortcuts phrases. Never "Tell CookFlow …": Siri takes that as a text message.
struct CookFlowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StepDoneIntent(),
            phrases: [
                "Finish this step in \(.applicationName)",
                "I'm done in \(.applicationName)",
                "\(.applicationName) I'm done",
                "Done with this step in \(.applicationName)",
                "\(.applicationName) done",
            ],
            shortTitle: "I'm done",
            systemImageName: "checkmark"
        )
        AppShortcut(
            intent: WhatsNextIntent(),
            phrases: [
                "Read the next step in \(.applicationName)",
                "What's next in \(.applicationName)",
                "What's the next step in \(.applicationName)",
                "Next step in \(.applicationName)",
                "\(.applicationName) what's next",
            ],
            shortTitle: "What's next",
            systemImageName: "forward"
        )
        AppShortcut(
            intent: RepeatStepIntent(),
            phrases: ["Repeat this step in \(.applicationName)", "\(.applicationName) repeat"],
            shortTitle: "Repeat",
            systemImageName: "repeat"
        )
        AppShortcut(
            intent: TimeLeftIntent(),
            phrases: ["Check the timers in \(.applicationName)", "How long left in \(.applicationName)", "How much time is left in \(.applicationName)"],
            shortTitle: "Time left",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: AddMinutesIntent(),
            phrases: ["Add five minutes in \(.applicationName)", "\(.applicationName) add five minutes"],
            shortTitle: "Add 5 minutes",
            systemImageName: "plus"
        )
    }
}
