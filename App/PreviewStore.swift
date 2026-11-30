#if DEBUG
import CookFlowCore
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
}
#endif
