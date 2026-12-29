import CookFlowCore
import Foundation

/// Common ingredients named in all 11 languages, with their aisle and allergens. Starter
/// recipes and swaps are written with these, and it finds "蚝油" and "oyster sauce" alike.
struct IngredientVocabulary: Sendable {
    struct Entry: Sendable {
        let id: String
        let emoji: String
        let aisle: AisleSection
        /// In English, as `RecipeEditorViewModel.allergenName` expects them.
        let allergens: [String]
        let names: [VoiceLanguage: String]

        func name(_ language: VoiceLanguage) -> String { names[language] ?? names[.english] ?? id }
    }

    /// The order of the languages in the text files.
    static let languages = VoiceLanguage.allCases
    static let shared = IngredientVocabulary(text: BundledText.load("ingredients"))

    let entries: [String: Entry]
    private let index: [String: (id: String, language: VoiceLanguage)]
    /// Longest first, so "dark soy sauce" is tried before "soy sauce".
    private let keys: [String]

    init(text: String) {
        var entries: [String: Entry] = [:]
        var index: [String: (id: String, language: VoiceLanguage)] = [:]
        for fields in BundledText.rows(text) where fields.count == 4 + Self.languages.count {
            let names = Dictionary(uniqueKeysWithValues: zip(Self.languages, fields[4...]))
            entries[fields[0]] = Entry(
                id: fields[0], emoji: fields[1], aisle: AisleSection(rawValue: fields[2]) ?? .other,
                allergens: fields[3].split(separator: ",").map(String.init), names: names
            )
            for language in Self.languages {
                // "Shrimp, peeled" is also just "shrimp".
                for name in [names[language] ?? "", (names[language] ?? "").components(separatedBy: ",")[0]] {
                    let key = DishName.key(UnitNormalizer.nameKey(name))
                    if !key.isEmpty, index[key] == nil { index[key] = (fields[0], language) }
                }
            }
        }
        self.entries = entries
        self.index = index
        keys = index.keys.sorted { ($0.count, $0) > ($1.count, $1) }
    }

    /// The entry an ingredient is, and the language it is named in: "Oyster sauce",
    /// "fresh lime juice", "蚝油".
    func find(_ name: String) -> (entry: Entry, language: VoiceLanguage)? {
        let key = DishName.key(UnitNormalizer.nameKey(name))
        guard !key.isEmpty else { return nil }
        let found = index[key] ?? keys.first { known in
            DishName.isCompact(known) ? known.count >= 2 && key.hasSuffix(known) : " \(key)".hasSuffix(" \(known)")
        }.flatMap { index[$0] }
        return found.flatMap { found in entries[found.id].map { ($0, found.language) } }
    }

    /// Plain foods the table only has specific kinds of.
    private static let general: [String: (emoji: String, aisle: AisleSection)] = [
        "chicken": ("🍗", .meat), "beef": ("🥩", .meat), "pork": ("🥩", .meat), "lamb": ("🥩", .meat), "fish": ("🐟", .meat), "salmon": ("🐟", .meat),
        "yogurt": ("🥛", .dairy), "yoghurt": ("🥛", .dairy), "milk": ("🥛", .dairy), "cream": ("🥛", .dairy), "cheese": ("🧀", .dairy),
    ]

    /// Emoji and aisle of the nearest entry: "chicken thighs, diced" is chicken. "Garlic
    /// powder" isn't garlic, so powders and sauces it doesn't know are just the pantry.
    func look(of name: String) -> (emoji: String, aisle: AisleSection)? {
        let short = name.components(separatedBy: ",")[0]
        if let found = find(short) { return (found.entry.emoji, found.entry.aisle) }
        let words = DishName.key(UnitNormalizer.nameKey(short)).split(separator: " ").map(String.init)
        let packed: Set = ["powder", "stock", "broth", "sauce", "paste", "oil", "flour", "vinegar", "cube", "seasoning", "masala"]
        guard packed.isDisjoint(with: words) else { return ("🫙", .pantry) }
        let padded = " \(words.joined(separator: " ")) "
        if let entry = keys.first(where: { !DishName.isCompact($0) && padded.contains(" \($0) ") }).flatMap({ index[$0] }).flatMap({ entries[$0.id] }) {
            return (entry.emoji, entry.aisle)
        }
        return words.lazy.compactMap { Self.general[$0] }.first
    }
}

extension RecipeDraft {
    /// Emoji and aisle for ingredients that came without them, as read from a web page
    /// without AI.
    func fillingIn(from vocabulary: IngredientVocabulary = .shared) -> RecipeDraft {
        var draft = self
        for index in draft.ingredients.indices {
            let one = draft.ingredients[index]
            guard one.emoji.isEmpty || one.category == .other, let look = vocabulary.look(of: one.name) else { continue }
            if one.emoji.isEmpty { draft.ingredients[index].emoji = look.emoji }
            if one.category == .other { draft.ingredients[index].category = look.aisle }
        }
        return draft
    }
}

/// The app's small text tables: one row per line, fields split by "|", "#" for notes.
enum BundledText {
    static func load(_ name: String) -> String {
        Bundle.main.url(forResource: name, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    static func rows(_ text: String) -> [[String]] {
        text.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }.map { line in
            line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }
}
