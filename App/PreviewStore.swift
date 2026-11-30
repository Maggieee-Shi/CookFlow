#if DEBUG
import CookFlowCore
import Foundation
import SwiftData

/// In-memory stores for SwiftUI previews.
@MainActor
enum PreviewStore {
    static func empty() -> ModelContainer {
        do {
            return try CookFlowStore.makeContainer(.memory)
        } catch {
            fatalError("Preview store failed: \(error)")
        }
    }

    static func sample() -> ModelContainer {
        let container = empty()
        SampleData.insertRecipes(into: container.mainContext)
        return container
    }

    /// A planned meal of every sample dish, starting now, for cooking mode previews.
    static func cookingSession(in container: ModelContainer) -> CookSession {
        let context = container.mainContext
        let recipes = (try? context.fetch(FetchDescriptor<Recipe>())) ?? []
        let session = CookSession(targetServeAt: nil)
        context.insert(session)
        session.recipes = recipes
        session.plan = (try? TimelinePlanner.preview(recipes: recipes, kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: Date()))?.plannedSteps ?? []
        return session
    }
}
#endif
