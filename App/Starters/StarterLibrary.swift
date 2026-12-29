import CookFlowCore
import Foundation

/// A recipe that comes with the app, written in all 11 languages.
struct StarterDish: Identifiable, Sendable, Hashable {
    struct Line: Sendable, Hashable {
        let ingredient: String
        let quantity: Double
        let unit: String?
        let isOptional: Bool
    }

    struct StepShape: Sendable, Hashable {
        let minutes: Int
        let hands: Int
        let equipment: EquipmentKind?
        let canHold: Int
        /// Positions of the steps it waits for.
        let after: [Int]
        /// Minutes of the quick version; nil when it's not done ahead.
        let quickMinutes: Int?
    }

    struct StepText: Sendable, Hashable {
        let text: String
        let doneWhen: String
        let why: String
        let quick: String
    }

    let id: String
    let emoji: String
    let servings: Int
    let names: [VoiceLanguage: String]
    let lines: [Line]
    let steps: [StepShape]
    var texts: [VoiceLanguage: [StepText]] = [:]

    func name(_ language: VoiceLanguage) -> String { names[language] ?? names[.english] ?? id }

    /// "clove" and the rest are only used for two or more, so the plural is right.
    private static let units: [String: [String]] = [
        "tbsp": ["tbsp", "大勺", "大匙", "大さじ", "큰술", "muỗng canh", "cda", "c. à s.", "EL", "cucch.", "c. sopa"],
        "tsp": ["tsp", "小勺", "小匙", "小さじ", "작은술", "muỗng cà phê", "cdta", "c. à c.", "TL", "cucch.no", "c. chá"],
        "clove": ["clove", "瓣", "瓣", "かけ", "쪽", "tép", "dientes", "gousses", "Zehen", "spicchi", "dentes"],
    ]

    private static func unit(_ unit: String?, _ language: VoiceLanguage) -> String? {
        guard let unit, let names = units[unit], let index = IngredientVocabulary.languages.firstIndex(of: language) else { return unit }
        return names[index]
    }

    /// The dish as a recipe in `language`, ready to look at and save.
    func draft(_ language: VoiceLanguage, vocabulary: IngredientVocabulary = .shared) -> RecipeDraft {
        let texts = texts[language] ?? texts[.english] ?? []
        let ids = steps.map { _ in UUID() }
        return RecipeDraft(
            title: name(language), emoji: emoji, servings: servings, source: .starter,
            ingredients: lines.compactMap { line in
                guard let entry = vocabulary.entries[line.ingredient] else { return nil }
                return IngredientDraft(name: entry.name(language), emoji: entry.emoji, quantity: line.quantity, unit: Self.unit(line.unit, language), category: entry.aisle, isOptional: line.isOptional)
            },
            steps: zip(steps, texts).enumerated().map { index, pair in
                let (shape, words) = pair
                return StepDraft(
                    id: ids[index], text: words.text, durationMin: shape.minutes, activeMin: shape.hands, equipment: shape.equipment,
                    dependsOn: shape.after.map { ids[$0] }, canHoldMin: shape.canHold, doneWhen: words.doneWhen, why: words.why,
                    isAhead: shape.quickMinutes != nil, quickText: words.quick, quickMinutes: shape.quickMinutes ?? 0
                )
            },
            searchNames: Set(names.values).subtracting([name(language)]).sorted()
        )
    }
}

/// Reads the starter recipes from the app's text files: `dishes` has the names, amounts
/// and times once; `steps-<language>` has the words.
struct StarterLibrary: Sendable {
    static let shared = StarterLibrary(
        dishes: BundledText.load("dishes"),
        steps: Dictionary(uniqueKeysWithValues: VoiceLanguage.allCases.map { ($0, BundledText.load("steps-\($0.rawValue)")) })
    )

    let dishes: [StarterDish]

    init(dishes text: String, steps: [VoiceLanguage: String]) {
        let words = steps.mapValues(Self.stepTexts)
        dishes = Self.sections(text).compactMap { head, rows in
            guard head.count == 3 + IngredientVocabulary.languages.count else { return nil }
            let lines = rows.filter { $0[0] == "i" }.map { row in
                StarterDish.Line(ingredient: row[1], quantity: row.count > 2 ? Double(row[2]) ?? 0 : 0,
                                 unit: row.count > 3 && !row[3].isEmpty ? row[3] : nil, isOptional: row.last == "optional")
            }
            let shapes = rows.filter { $0[0] == "s" }.enumerated().map { index, row in
                let after = row.count > 5 && !row[5].isEmpty ? row[5].split(separator: ",").compactMap { Int($0) }.filter { $0 > 0 }.map { $0 - 1 } : index == 0 ? [] : [index - 1]
                return StarterDish.StepShape(minutes: Int(row[1]) ?? 1, hands: Int(row[2]) ?? 0, equipment: EquipmentKind(rawValue: row[3]),
                                             canHold: Int(row[4]) ?? 0, after: after, quickMinutes: row.count > 6 ? Int(row[6]) : nil)
            }
            var dish = StarterDish(id: head[0], emoji: head[1], servings: Int(head[2]) ?? 2,
                                   names: Dictionary(uniqueKeysWithValues: zip(IngredientVocabulary.languages, head[3...])), lines: lines, steps: shapes)
            dish.texts = words.compactMapValues { $0[head[0]] }
            return dish
        }
    }

    private static func stepTexts(_ text: String) -> [String: [StarterDish.StepText]] {
        Dictionary(sections(text).map { head, rows in
            (head[0], rows.map { row in
                StarterDish.StepText(text: row[0], doneWhen: row.count > 1 ? row[1] : "", why: row.count > 2 ? row[2] : "", quick: row.count > 3 ? row[3] : "")
            })
        }, uniquingKeysWith: { first, _ in first })
    }

    /// Rows grouped under their "@id|…" line.
    private static func sections(_ text: String) -> [(head: [String], rows: [[String]])] {
        var result: [(head: [String], rows: [[String]])] = []
        for row in BundledText.rows(text) {
            if row[0].hasPrefix("@") {
                result.append(([String(row[0].dropFirst())] + row.dropFirst(), []))
            } else if !result.isEmpty {
                result[result.count - 1].rows.append(row)
            }
        }
        return result
    }
}
