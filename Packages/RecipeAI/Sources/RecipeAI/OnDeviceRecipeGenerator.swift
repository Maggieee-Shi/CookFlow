import CookFlowCore
import CoreGraphics
import Foundation
import FoundationModels

/// The production generator: Apple's on-device Foundation Model with guided
/// generation into `GeneratedRecipe`. Nothing leaves the device.
public struct OnDeviceRecipeGenerator: RecipeGenerating {
    /// The on-device context is about 4,096 tokens; keep the input well under that.
    static let maxInputCharacters = 6_000

    static let instructions = """
        You turn dishes and recipe text into clear home-cooking recipes. \
        Use metric amounts where you can. List every ingredient the steps use, including sauces and oils. \
        Write each step as one short sentence. \
        For every step, give its total minutes and how many of those the cook is busy with their hands; \
        simmering, baking, resting and rice cooking are hands-off. \
        Say which earlier steps each step has to wait for, so steps that can happen at the same time aren't chained. \
        Pick the equipment each step uses. If something is unclear, make a sensible guess; the cook will review it.
        """

    public init() {}

    public var isAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    public var supportsPhotos: Bool {
        guard isAvailable else { return false }
        if #available(iOS 27.0, macOS 27.0, *) {
            return SystemLanguageModel.default.capabilities.contains(.vision)
        }
        return false
    }

    public func recipe(from image: CGImage?, note: String?) async throws -> RecipeDraft {
        guard isAvailable else { throw RecipeAIError.unavailable }
        let cleanNote = note.map(Self.clip)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let image else {
            guard !cleanNote.isEmpty else { throw RecipeAIError.nothingToDraft }
            return try await recipe(fromText: cleanNote)
        }
        guard #available(iOS 27.0, macOS 27.0, *), supportsPhotos else { throw RecipeAIError.photosUnsupported }
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = Self.photoPrompt(note: cleanNote)
        let generated = try await Self.run {
            try await session.respond(generating: GeneratedRecipe.self) {
                prompt
                Attachment(image)
            }.content
        }
        return RecipeDraftMapper.draft(from: generated, source: .photo)
    }

    public func recipe(fromText text: String) async throws -> RecipeDraft {
        guard isAvailable else { throw RecipeAIError.unavailable }
        let input = Self.clip(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { throw RecipeAIError.nothingToDraft }
        let session = LanguageModelSession(instructions: Self.instructions)
        let generated = try await Self.run {
            try await session.respond(to: Self.textPrompt(input), generating: GeneratedRecipe.self).content
        }
        let source: RecipeSource = input.lowercased().hasPrefix("http") ? .link : .text
        return RecipeDraftMapper.draft(from: generated, source: source)
    }

    // MARK: Prompts

    static func photoPrompt(note: String) -> String {
        var prompt = "Write a recipe to cook the dish in this photo at home."
        if !note.isEmpty { prompt += " The cook's note about it: \(note)" }
        return prompt + languageNote()
    }

    /// A photo has no language of its own, so its recipe is written in the app's.
    static func languageNote(_ language: String = Bundle.main.preferredLocalizations.first ?? "en") -> String {
        guard !language.hasPrefix("en"), let name = Locale(identifier: "en").localizedString(forIdentifier: language) else { return "" }
        return " Write the title, ingredients and steps in \(name)."
    }

    static func textPrompt(_ text: String) -> String {
        "Write a clear recipe from this text. It may be a full recipe, a menu entry or a short description. Keep the language it is written in:\n\n\(text)"
    }

    static func clip(_ text: String) -> String {
        text.count > maxInputCharacters ? String(text.prefix(maxInputCharacters)) : text
    }

    /// Maps the framework's errors to ones the UI can explain.
    private static func run<T>(_ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch let error as LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize:
                throw RecipeAIError.generationFailed(String(localized: "the text is too long. Try a shorter part of it."))
            case .guardrailViolation, .refusal:
                throw RecipeAIError.generationFailed(String(localized: "the model wouldn't write this one. Try typing it instead."))
            case .assetsUnavailable:
                throw RecipeAIError.unavailable
            default:
                throw RecipeAIError.generationFailed(error.localizedDescription)
            }
        }
    }
}
