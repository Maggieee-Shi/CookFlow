import CookFlowCore
import CoreGraphics
import Foundation

/// Turns a dish photo or recipe text into a draft the user reviews before saving.
/// The UI codes against this protocol so previews and tests use `MockRecipeGenerator`.
public protocol RecipeGenerating: Sendable {
    /// Apple Intelligence is on and the on-device model is ready.
    var isAvailable: Bool { get }
    /// The model can look at photos (iOS 27 vision capability). Text works without it.
    var supportsPhotos: Bool { get }
    /// Drafts a recipe from a photo of the dish, with the cook's optional note.
    func recipe(from image: CGImage?, note: String?) async throws -> RecipeDraft
    /// Drafts a recipe from text: a pasted recipe, a menu's text, or a description.
    func recipe(fromText text: String) async throws -> RecipeDraft
    /// Prepares an author's recipe for cooking: sorts its ingredients and times its steps,
    /// keeping the author's words. Works without the model too, less precisely.
    func recipe(from source: SourceRecipe) async throws -> RecipeDraft
    /// Suggests something common to use instead of `ingredient` in `dish`; marked `isAI`,
    /// because nobody has checked it. Nil if it has no useful idea.
    func swap(for ingredient: IngredientDraft, in dish: String) async throws -> IngredientSwap?
}

public enum RecipeAIError: Error, Sendable, Hashable {
    /// Apple Intelligence is off, not supported, or still downloading.
    case unavailable
    /// This device's model can't read photos.
    case photosUnsupported
    /// No photo and no text to work from.
    case nothingToDraft
    /// The model couldn't produce a recipe (for example a safety refusal or a too-long input).
    case generationFailed(String)
}

extension RecipeAIError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "Apple Intelligence isn't available on this iPhone right now.")
        case .photosUnsupported: String(localized: "This iPhone can't draft recipes from photos. Paste or type the recipe instead.")
        case .nothingToDraft: String(localized: "There's nothing to make a recipe from yet.")
        case .generationFailed(let reason): String(localized: "Couldn't draft a recipe: \(reason)")
        }
    }
}

/// A generator that returns a fixed result, for SwiftUI previews and view-model tests.
public struct MockRecipeGenerator: RecipeGenerating {
    public var isAvailable: Bool
    public var supportsPhotos: Bool
    public var result: Result<RecipeDraft, RecipeAIError>
    /// How long a call pretends to take, so previews show the loading state.
    public var delay: Duration

    public init(
        isAvailable: Bool = true, supportsPhotos: Bool = true,
        result: Result<RecipeDraft, RecipeAIError> = .success(MockRecipeGenerator.sampleDraft),
        delay: Duration = .zero
    ) {
        self.isAvailable = isAvailable
        self.supportsPhotos = supportsPhotos
        self.result = result
        self.delay = delay
    }

    public func recipe(from image: CGImage?, note: String?) async throws -> RecipeDraft {
        guard isAvailable else { throw RecipeAIError.unavailable }
        guard supportsPhotos else { throw RecipeAIError.photosUnsupported }
        if delay > .zero { try await Task.sleep(for: delay) }
        return try result.get()
    }

    public func recipe(fromText text: String) async throws -> RecipeDraft {
        guard isAvailable else { throw RecipeAIError.unavailable }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw RecipeAIError.nothingToDraft }
        if delay > .zero { try await Task.sleep(for: delay) }
        return try result.get()
    }

    public func recipe(from source: SourceRecipe) async throws -> RecipeDraft {
        guard source.isComplete else { throw RecipeAIError.nothingToDraft }
        if delay > .zero { try await Task.sleep(for: delay) }
        return PlainTextRecipeParser.draft(from: source)
    }

    public func swap(for ingredient: IngredientDraft, in dish: String) async throws -> IngredientSwap? {
        guard isAvailable else { throw RecipeAIError.unavailable }
        return IngredientSwap(parts: [.init("Lemon juice", ingredient.quantity, ingredient.unit)], effect: "Sharper", isAI: true)
    }

    /// Red-braised pork belly, as the model might draft it.
    public static var sampleDraft: RecipeDraft {
        let prep = StepDraft(text: "Cut the pork into cubes and slice the ginger.", durationMin: 15, activeMin: 15)
        let sear = StepDraft(text: "Sear the pork and melt the sugar until amber.", durationMin: 8, activeMin: 8, equipment: .burner, dependsOn: [prep.id])
        let simmer = StepDraft(text: "Add soy sauce, ginger and water; cover and simmer.", durationMin: 45, activeMin: 2, equipment: .burner, dependsOn: [sear.id], canHoldMin: 20)
        return RecipeDraft(
            title: "Red-braised pork belly", emoji: "🐷", servings: 4, source: .photo,
            ingredients: [
                IngredientDraft(name: "Pork belly", emoji: "🥩", quantity: 600, unit: "g", category: .meat),
                IngredientDraft(name: "Soy sauce", emoji: "🫙", quantity: 3, unit: "tbsp", category: .pantry),
                IngredientDraft(name: "Rock sugar", emoji: "🍬", quantity: 30, unit: "g", category: .pantry),
            ],
            steps: [prep, sear, simmer],
            isAIDraft: true, allergens: ["soy", "wheat"]
        )
    }
}
