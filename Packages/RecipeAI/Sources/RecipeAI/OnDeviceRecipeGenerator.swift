import CookFlowCore
import CoreGraphics
import Foundation
import FoundationModels
import NaturalLanguage

/// The production generator: Apple's on-device Foundation Model with guided generation.
/// Nothing leaves the device.
///
/// The model is small, so a recipe is made in short passes, each with its own session:
/// 1. sort the dish by how it's cooked, to pick the outline (`Technique.outline`);
/// 2. list the ingredients;
/// 3. write the outline's steps for this dish, in the cook's language.
/// A recipe that already has an author keeps the author's words and only gets timing.
public struct OnDeviceRecipeGenerator: RecipeGenerating {
    /// The on-device context is about 4,096 tokens; keep the input well under that.
    static let maxInputCharacters = 3_500
    /// Steps timed, and ingredient lines sorted, in one go.
    static let batch = 10

    /// Apple's safety filter turns down harmless cooking texts when they get long or
    /// strict, so this stays short. Try changes with `LiveModelTests`.
    static let instructions = """
        You write complete, authentic home recipes for beginners. Give amounts, heat and time in every step. Keep every ingredient the cook names.
        """

    static let timingInstructions = """
        You plan cooking time. For each numbered step give the total minutes, the minutes the cook is busy with their hands, and the equipment. Examples:
        "Dice the onion": 4 minutes, 4 hands-on, none. "Whisk the sauce": 2 minutes, 2 hands-on, none.
        "Fry the garlic for 15 seconds": 1 minute, 1 hands-on, wok. "Sear 3 minutes a side": 6 minutes, 6 hands-on, burner.
        "Marinate 30 minutes": 30 minutes, 2 hands-on, none. "Simmer 1 hour": 60 minutes, 2 hands-on, burner. "Bake 25 minutes": 25 minutes, 1 hands-on, oven.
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
        // The model names what it sees first; writing from the name gives a far better recipe.
        let seen = try await Self.run {
            try await LanguageModelSession(instructions: "You name dishes in photos.").respond {
                Self.photoPrompt(note: cleanNote)
                Attachment(image)
            }.content
        }
        return try await write(dish: cleanNote.isEmpty ? seen : "\(seen)\n\(cleanNote)", source: .photo, language: Self.appLanguage)
    }

    public func recipe(fromText text: String) async throws -> RecipeDraft {
        guard isAvailable else { throw RecipeAIError.unavailable }
        // A full recipe keeps its author's words.
        if let source = SourceRecipe(text: text) { return try await recipe(from: source) }
        let input = Self.clip(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { throw RecipeAIError.nothingToDraft }
        return try await write(dish: input, source: .ai, language: Self.appLanguage)
    }

    public func recipe(from source: SourceRecipe) async throws -> RecipeDraft {
        guard source.isComplete else { throw RecipeAIError.nothingToDraft }
        // The words are already there, so a pass that fails costs only polish.
        guard isAvailable else { return PlainTextRecipeParser.draft(from: source) }
        async let list = try? Self.sort(source.ingredients, dish: source.title)
        // Chinese steps say enough by themselves; the small model gives them all the same time.
        let readsItself = Self.dominantLanguage(source.steps.joined(separator: "\n"))?.hasPrefix("zh") ?? false
        async let times = readsItself ? [] : Self.time(source.steps, dish: source.title)
        let draft = await RecipeDraftMapper.draft(from: source, ingredients: list, timings: times)
        try Task.checkCancellation()
        return draft
    }

    public func swap(for ingredient: IngredientDraft, in dish: String) async throws -> IngredientSwap? {
        guard isAvailable else { throw RecipeAIError.unavailable }
        let tongue = Self.languageName(Self.language(of: "\(dish) \(ingredient.name)"))
        let amount = ingredient.amountText.isEmpty ? "some" : ingredient.amountText
        let idea = try await Self.run {
            try await LanguageModelSession(instructions: "You know which ingredients can replace each other in home cooking.").respond(
                to: "\(Self.harmless(dish).prefix(100)) needs \(amount) \(ingredient.name), and the cook has none. Name one common ingredient that gives the closest taste, with its amount. Write in \(tongue).",
                generating: GeneratedSwap.self, options: GenerationOptions(sampling: .greedy)
            ).content
        }
        let name = idea.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.lowercased() != ingredient.name.lowercased() else { return nil }
        let unit = idea.unit.trimmingCharacters(in: .whitespaces)
        let part = idea.quantity > 0 ? IngredientSwap.Part(name, idea.quantity, unit.isEmpty ? nil : unit) : .init(name, ingredient.quantity, ingredient.unit)
        return IngredientSwap(parts: [part], effect: idea.change, isAI: true)
    }

    // MARK: Passes

    private func write(dish: String, source: RecipeSource, language: Locale.Language) async throws -> RecipeDraft {
        let kind = await Self.kind(of: dish)
        let stages = kind.technique.outline(main: kind.main)
        let tongue = Self.languageName(language)
        let name = Self.harmless(dish)
        var what = try await Self.run {
            try await LanguageModelSession(instructions: Self.instructions).respond(
                to: Self.dishPrompt(name, language: tongue), generating: GeneratedDish.self,
                options: GenerationOptions(temperature: 0.2)
            ).content
        }
        // A short dish name is the title as typed, unless it is in another language than
        // the app: the model tends to change it.
        if source == .ai, !dish.contains("\n"), dish.count <= 60, AppLanguage.typed(dish).map({ $0.isChinese == AppLanguage.current.isChinese }) ?? true { what.title = dish.capitalizedStart }
        try Task.checkCancellation()
        what.ingredients = Self.tidy(what.ingredients)
        let filled = stages.compactMap { $0.filled(with: what.ingredients) }
        var steps: [GeneratedStep] = []
        for stage in filled {
            try Task.checkCancellation()
            steps.append(await Self.step(stage, dish: String(name.prefix(200)), language: tongue))
        }
        try Task.checkCancellation()
        return RecipeDraftMapper.draft(from: what, steps: steps, stages: filled, source: source)
    }

    /// One stage in the cook's language and for this dish. Each has its own short request,
    /// so no step can be skipped, merged or repeated. If the model turns one down, the
    /// outline's own words are still right, only in English.
    private static func step(_ stage: Stage, dish: String, language: String) async -> GeneratedStep {
        let written = try? await LanguageModelSession(instructions: instructions).respond(
            to: stepPrompt(stage, dish: dish, language: language), generating: GeneratedStep.self,
            options: GenerationOptions(sampling: .greedy)
        ).content
        guard let written, !written.text.isEmpty else {
            return GeneratedStep(text: stage.brief, doneWhen: stage.done, why: stage.why, quickVersion: stage.quick)
        }
        return written
    }

    /// The small model repeats itself in lists and adds tools to them.
    static func tidy(_ ingredients: [GeneratedDishIngredient]) -> [GeneratedDishIngredient] {
        var seen = Set<String>()
        return ingredients.compactMap { one in
            var one = one
            let name = one.item.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(name).inserted else { return nil }
            guard !["towel", "pan", "grill", "board", "wok", "pot", "rack", "bowl"].contains(where: { name.split(separator: " ").contains(Substring($0)) || name.hasSuffix($0 + "s") }) else { return nil }
            if one.item.unit.lowercased().hasPrefix("clove"), !["garlic", "蒜", "にんにく", "ニンニク", "마늘", "tỏi", "ajo", "ail", "knoblauch", "aglio", "alho"].contains(where: name.contains) { one.item.unit = "" }
            return one
        }
    }

    static func kind(of dish: String) async -> DishKind {
        let kind = try? await LanguageModelSession(instructions: "You are an experienced cook.").respond(
            to: "How is this dish mainly cooked, and what is its main ingredient?\n\(harmless(dish).prefix(400))", generating: DishKind.self,
            options: GenerationOptions(sampling: .greedy)
        ).content
        var result = kind ?? DishKind(technique: .other, main: .other)
        // The model calls fried rice a stir-fry, which leaves the rice out.
        if dish.contains(friedRiceNames) { result.technique = .friedRice }
        return result
    }

    private static var friedRiceNames: Regex<Substring> {
        /fried rice|炒饭|炒飯|チャーハン|焼き飯|볶음밥|cơm chiên|cơm rang|nasi goreng|arroz frito|arroz chaufa|riz (?:sauté|frit|cantonais)|gebratener reis|riso (?:fritto|alla cantonese)/.ignoresCase()
    }

    /// Apple's safety filter takes some dish names literally: "crying tiger" reads as
    /// hurting an animal. The cook still sees the name they typed.
    static func harmless(_ dish: String) -> String {
        dish.replacing(/(?:crying|weeping)\s+tiger/.ignoresCase(), with: "Seua rong hai, Thai grilled")
    }

    /// Timing for every step it can; the mapper reads the rest from the step's own words.
    static func time(_ steps: [String], dish: String) async -> [GeneratedTiming] {
        var result: [GeneratedTiming] = []
        for start in stride(from: 0, to: steps.count, by: batch) {
            let end = min(start + batch, steps.count)
            let lines = (start..<end).map { "\($0 + 1). \(steps[$0].prefix(300))" }.joined(separator: "\n")
            let timings = try? await LanguageModelSession(instructions: timingInstructions).respond(
                to: "\(dish)\n\(lines)", generating: GeneratedTimings.self, options: GenerationOptions(sampling: .greedy)
            ).content
            result += (timings?.steps ?? []).filter { $0.number > start && $0.number <= end }
        }
        return result
    }

    static func sort(_ lines: [String], dish: String) async throws -> GeneratedIngredientList {
        var whole: GeneratedIngredientList?
        for start in stride(from: 0, to: lines.count, by: batch) {
            let part = lines[start..<min(start + batch, lines.count)]
            let sorted = try await LanguageModelSession(instructions: "You sort the ingredient lines of a recipe. Keep each name in the language it is written in.").respond(
                to: "\(dish)\n" + part.map { "- \($0.prefix(120))" }.joined(separator: "\n"),
                generating: GeneratedIngredientList.self, options: GenerationOptions(sampling: .greedy)
            ).content
            if whole == nil { whole = sorted } else {
                whole?.ingredients += sorted.ingredients
                whole?.allergens += sorted.allergens
            }
        }
        guard let whole else { throw RecipeAIError.nothingToDraft }
        return whole
    }

    // MARK: Prompts

    static func photoPrompt(note: String) -> String {
        var prompt = "Name the dish in this photo and list the main ingredients you can see, in two sentences."
        if !note.isEmpty { prompt += " The cook's note about it: \(note)" }
        return prompt
    }

    static func dishPrompt(_ text: String, language: String) -> String {
        "List the ingredients to cook this dish at home the traditional way, with amounts for 2 people unless it says otherwise. It may be a dish name, a menu entry or a description. Food only, no tools or water, each once. Write in \(language).\n\n\(text)"
    }

    static func stepPrompt(_ stage: Stage, dish: String, language: String) -> String {
        """
        This is one step of cooking \(dish). Write it in \(language) for this dish. \
        Keep every action, amount, time and temperature. Leave out only what is about other dishes. Add nothing.

        text: \(stage.brief)
        doneWhen: \(stage.done)
        why: \(stage.why.isEmpty ? "(empty)" : stage.why)
        quickVersion: \(stage.quick.isEmpty ? "(empty)" : stage.quick)
        """
    }

    /// Recipes are written in the language the app is shown in.
    static var appLanguage: Locale.Language { Locale.Language(identifier: AppLanguage.current.rawValue) }

    /// The language the text is written in; the app's when it can't tell.
    static func language(of text: String) -> Locale.Language {
        let app = appLanguage
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        // Dish names are short and full of foreign words ("Pho bo"), so only a clear answer counts.
        guard let (best, sure) = recognizer.languageHypotheses(withMaximum: 1).first, sure > 0.6 else { return app }
        return Locale.Language(identifier: best.rawValue)
    }

    static func dominantLanguage(_ text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue
    }

    static func languageName(_ language: Locale.Language) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: language.maximalIdentifier.hasPrefix("zh") ? language.minimalIdentifier : language.languageCode?.identifier ?? "en") ?? "English"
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
        } catch {
            // iOS 27 reports the same problems with a new type.
            if #available(iOS 27.0, macOS 27.0, *), let error = error as? LanguageModelError {
                switch error {
                case .contextSizeExceeded:
                    throw RecipeAIError.generationFailed(String(localized: "the text is too long. Try a shorter part of it."))
                case .guardrailViolation, .refusal:
                    throw RecipeAIError.generationFailed(String(localized: "the model wouldn't write this one. Try typing it instead."))
                default:
                    throw RecipeAIError.generationFailed(error.localizedDescription)
                }
            }
            throw error
        }
    }
}

private extension String {
    var capitalizedStart: String { prefix(1).uppercased() + dropFirst() }
}
