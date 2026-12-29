import Foundation

/// A recipe in its author's own words, read from a web page or a full pasted recipe.
/// Its steps are kept as written; only timing and equipment are worked out from them.
public struct SourceRecipe: Sendable, Hashable {
    public var title: String
    public var servings: Int?
    public var ingredients: [String]
    public var steps: [String]
    public var url: URL?
    public var siteName: String

    public init(title: String, servings: Int? = nil, ingredients: [String], steps: [String], url: URL? = nil, siteName: String = "") {
        self.title = title
        self.servings = servings
        self.ingredients = ingredients
        self.steps = steps
        self.url = url
        self.siteName = siteName
    }

    /// Enough to cook from.
    public var isComplete: Bool { !ingredients.isEmpty && !steps.isEmpty }

    /// A full pasted recipe, split into its lines; nil for a dish name, a menu entry or prose.
    public init?(text: String) {
        let draft = PlainTextRecipeParser.parse(text)
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count >= 5, draft.ingredients.count >= 2, draft.steps.count >= 2 else { return nil }
        self.init(title: draft.title, servings: PlainTextRecipeParser.servings(in: text),
                  ingredients: draft.ingredients.map { [$0.amountText, $0.name].filter { !$0.isEmpty }.joined(separator: " ") },
                  steps: draft.steps.map(\.text))
    }
}

extension PlainTextRecipeParser {
    /// "Serves 4", "4 servings", "4人分", "4 Portionen".
    static func servings(in text: String) -> Int? {
        let patterns = [
            /(?:serves|servings|yield|makes|para|pour|für|per|porções|rende)\D{0,12}(\d{1,2})/.ignoresCase(),
            /(\d{1,2})\s*(?:servings|people|portions|porciones|personas|personnes|Portionen|Personen|persone|porzioni|porções|pessoas|人份|人分|인분|người|phần)/.ignoresCase(),
        ]
        for pattern in patterns {
            if let match = text.firstMatch(of: pattern), let n = Int(match.output.1), (1...24).contains(n) { return n }
        }
        return nil
    }

    /// The recipe read without AI, keeping the author's words.
    public static func draft(from source: SourceRecipe) -> RecipeDraft {
        var steps: [StepDraft] = []
        for text in source.steps { steps.append(step(text, after: steps.last)) }
        return RecipeDraft(title: source.title, servings: source.servings ?? 2, source: source.url == nil ? .text : .link,
                           ingredients: source.ingredients.map(ingredient), steps: markingAhead(steps), isAIDraft: true,
                           sourceURL: source.url?.absoluteString, sourceName: source.siteName)
    }
}
