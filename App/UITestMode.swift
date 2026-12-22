import CookFlowCore
import Foundation
import RecipeAI
import Shopping
import SwiftData
import SwiftUI

/// The `-uiTesting` launch argument the main-flow UI test passes (DEBUG builds only):
/// an empty in-memory store with no sample recipes, and Apple Intelligence treated as
/// off, so pasted text is read by the line-by-line parser and the test gives the same
/// result on every simulator.
enum UITestMode {
    static var isOn: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
        #else
        false
        #endif
    }

    /// `-uiTestingSamples` as well: start with the three sample recipes planned for tonight.
    @MainActor
    static func addSamplesIfAsked(to context: ModelContext) {
        #if DEBUG
        guard isOn, ProcessInfo.processInfo.arguments.contains("-uiTestingSamples") else { return }
        let recipes = SampleData.insertRecipes(into: context)
        let session = CookSession(targetServeAt: nil)
        context.insert(session)
        session.recipes = recipes
        try? context.save()
        #endif
    }

    static var recipeGenerator: any RecipeGenerating {
        isOn ? MockRecipeGenerator(isAvailable: false, supportsPhotos: false) : OnDeviceRecipeGenerator()
    }
}

extension View {
    /// In UI tests, Reminders is a list in memory, so no permission question appears.
    @ViewBuilder
    func uiTestFakes() -> some View {
        if UITestMode.isOn {
            let store = InMemoryReminderStore(access: .granted)
            environment(\.groceryProviders, [RemindersProvider(store: store)])
                .environment(\.startReminders, StartReminders(store: store, notifier: RecordingStartNotifier()))
        } else {
            self
        }
    }
}
