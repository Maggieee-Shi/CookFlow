import AppIntents
import CookFlowCore
import Foundation
import RecipeAI
import SwiftData
import SwiftUI

@main
struct CookFlowApp: App {
    let container: ModelContainer
    @State private var language = LanguageSetting()

    init() {
        // Unit tests run inside the app; give them a throwaway store with no iCloud sync.
        let isTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        var usesThrowawayStore = isTestHost || UITestMode.isOn
        #if DEBUG
        usesThrowawayStore = usesThrowawayStore || CloudSchemaSetup.isOn
        #endif
        do {
            container = try CookFlowStore.makeContainer(usesThrowawayStore ? .memory : .cloud)
        } catch {
            // Without its store the app can't do anything useful; fail loudly in every build.
            fatalError("Could not open the CookFlow store: \(error)")
        }
        // Siri's cooking commands (CookingIntents) work on the same store.
        let container = container
        AppDependencyManager.shared.add(dependency: { container })
        #if DEBUG
        if CloudSchemaSetup.isOn { CloudSchemaSetup.runAndQuit() }
        if !usesThrowawayStore { seedSampleRecipes() }
        UITestMode.addSamplesIfAsked(to: container.mainContext)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .id(language.current)
                .environment(language)
                .environment(\.locale, language.current.locale)
                .environment(\.recipeGenerator, UITestMode.recipeGenerator)
                .uiTestFakes()
        }
        .modelContainer(container)
    }

    #if DEBUG
    /// Fills an empty store with the three sample recipes so screens have data to show.
    @MainActor
    private func seedSampleRecipes() {
        do {
            try SampleData.seedIfEmpty(container.mainContext)
        } catch {
            print("Seeding sample recipes failed: \(error)")
        }
    }
    #endif
}
