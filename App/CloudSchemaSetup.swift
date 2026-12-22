#if DEBUG
import CookFlowCore
import CoreData
import Foundation
import SwiftData

/// The `-initCloudSchema` launch argument (DEBUG builds only): creates every CookFlow
/// record type in CloudKit's development database, then quits. Run it on a device signed
/// in to iCloud after changing a model, then deploy the schema to production in the
/// CloudKit Console. Uses a throwaway store, so the real library isn't opened.
enum CloudSchemaSetup {
    static let containerID = "iCloud.app.cookflow.CookFlow"

    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-initCloudSchema") }

    private struct SetupError: Error, CustomStringConvertible { let description: String }

    /// Off the main thread: the CloudKit call blocks for many seconds.
    static func runAndQuit() {
        Task.detached {
            do {
                try createSchema()
                print("CloudKit schema: created")
                exit(0)
            } catch {
                print("CloudKit schema: failed: \(error)")
                exit(1)
            }
        }
    }

    private static func createSchema() throws {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: CookFlowStore.models) else {
            throw SetupError(description: "couldn't build the data model")
        }
        let folder = URL.temporaryDirectory.appending(path: "schema-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let description = NSPersistentStoreDescription(url: folder.appending(path: "schema.store"))
        description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: containerID)
        description.shouldAddStoreAsynchronously = false
        let container = NSPersistentCloudKitContainer(name: "CookFlow", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        var loadError: (any Error)?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        try container.initializeCloudKitSchema()
        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }
    }
}
#endif
