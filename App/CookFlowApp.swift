import CookFlowCore
import SwiftData
import SwiftUI

@main
struct CookFlowApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try CookFlowStore.makeContainer(.cloud)
        } catch {
            // Without its store the app can't do anything useful; fail loudly in every build.
            fatalError("Could not open the CookFlow store: \(error)")
        }
        #if DEBUG
        seedSampleRecipes()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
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
