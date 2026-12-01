import Foundation
import SwiftData

/// Builds the app's SwiftData container.
public enum CookFlowStore {
    /// Where the data lives.
    public enum Storage: Sendable {
        /// The app's default store, synced through the CloudKit private database when the
        /// app has the iCloud entitlement; local only when it doesn't (unsigned builds).
        case cloud
        /// A local file with no sync; for tests.
        case file(URL)
        /// Memory only; for previews and tests.
        case memory
    }

    public static var models: [any PersistentModel.Type] {
        [Recipe.self, Ingredient.self, Step.self, Equipment.self, PantryItem.self, CookSession.self, CookPhoto.self]
    }

    public static var schema: Schema {
        Schema(models)
    }

    public static func makeContainer(_ storage: Storage) throws -> ModelContainer {
        let configuration = switch storage {
        case .cloud:
            ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        case .file(let url):
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        case .memory:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
