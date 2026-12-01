import Foundation
import RecipeAI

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

    static var recipeGenerator: any RecipeGenerating {
        isOn ? MockRecipeGenerator(isAvailable: false, supportsPhotos: false) : OnDeviceRecipeGenerator()
    }
}
