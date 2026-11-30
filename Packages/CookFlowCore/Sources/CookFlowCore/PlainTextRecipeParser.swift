import Foundation

/// Reads a pasted recipe line by line, without AI, so pasting works on every iPhone.
/// The result is a draft for the user to review: the first line is the title, lines
/// that start with an amount are ingredients, numbered lines are steps.
public enum PlainTextRecipeParser {
    static let units: Set<String> = [
        "g", "kg", "mg", "ml", "l", "cl", "dl", "tbsp", "tsp", "cup", "cups", "oz", "lb",
        "clove", "cloves", "slice", "slices", "piece", "pieces", "can", "cans", "pinch", "bunch", "stalk", "stalks", "sprig", "sprigs",
    ]
    private static let ingredientHeaders = ["ingredients", "ingredient", "you'll need", "you will need"]
    private static let stepHeaders = ["method", "steps", "directions", "instructions", "preparation"]

    public static func parse(_ text: String) -> RecipeDraft {
        var lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var draft = RecipeDraft(title: "", source: .text, isAIDraft: true)
        guard !lines.isEmpty else { return draft }
        draft.title = lines.removeFirst().trimmingCharacters(in: CharacterSet(charactersIn: "#*: ")).replacingOccurrences(of: "Recipe:", with: "").trimmingCharacters(in: .whitespaces)

        enum Mode { case unknown, ingredients, steps }
        var mode = Mode.unknown
        var steps: [StepDraft] = []
        for line in lines {
            let lower = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ":# "))
            if ingredientHeaders.contains(lower) { mode = .ingredients; continue }
            if stepHeaders.contains(lower) { mode = .steps; continue }
            if let numbered = stripStepNumber(line) {
                steps.append(step(numbered, after: steps.last))
                mode = .steps
            } else if mode == .steps {
                steps.append(step(stripBullet(line), after: steps.last))
            } else if mode == .ingredients || startsWithAmount(stripBullet(line)) || isBullet(line) {
                draft.ingredients.append(ingredient(stripBullet(line)))
            } else {
                steps.append(step(line, after: steps.last))
            }
        }
        draft.steps = steps
        return draft
    }

    // MARK: Ingredients

    static func ingredient(_ line: String) -> IngredientDraft {
        var tokens = line.split(separator: " ").map(String.init)
        var quantityTokens: [String] = []
        while let first = tokens.first, AmountParser.parse(first).quantity > 0, AmountParser.parse(first).unit == nil {
            quantityTokens.append(tokens.removeFirst())
        }
        // "600g pork" (number glued to unit)
        if quantityTokens.isEmpty, let first = tokens.first {
            let glued = AmountParser.parse(first)
            if glued.quantity > 0, let unit = glued.unit, units.contains(unit.lowercased()) {
                tokens.removeFirst()
                return IngredientDraft(name: tokens.joined(separator: " ").capitalizedFirst, quantity: glued.quantity, unit: unit)
            }
        }
        let quantity = AmountParser.parse(quantityTokens.joined(separator: " ")).quantity
        var unit: String?
        if let first = tokens.first, units.contains(first.lowercased().trimmingCharacters(in: .punctuationCharacters)) {
            unit = first.trimmingCharacters(in: .punctuationCharacters)
            tokens.removeFirst()
            if tokens.first?.lowercased() == "of" { tokens.removeFirst() }
        }
        let name = tokens.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;. "))
        let optional = name.lowercased().contains("optional")
        let cleaned = name.replacingOccurrences(of: "(optional)", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ", optional", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        return IngredientDraft(name: cleaned.capitalizedFirst, quantity: quantity, unit: unit, isOptional: optional)
    }

    static func startsWithAmount(_ line: String) -> Bool {
        guard let first = line.split(separator: " ").first else { return false }
        return AmountParser.parse(String(first)).quantity > 0
    }

    private static func isBullet(_ line: String) -> Bool {
        ["-", "•", "*", "–"].contains { line.hasPrefix($0) }
    }

    private static func stripBullet(_ line: String) -> String {
        isBullet(line) ? String(line.dropFirst()).trimmingCharacters(in: .whitespaces) : line
    }

    // MARK: Steps

    /// "1. Cut the pork" / "2) Sear" / "Step 3: Simmer" → the text; nil if not numbered.
    static func stripStepNumber(_ line: String) -> String? {
        let pattern = /^(?:step\s*)?(\d{1,2})\s*[.):\-]\s*(.+)$/.ignoresCase()
        guard let match = line.wholeMatch(of: pattern) else { return nil }
        return String(match.output.2)
    }

    static func step(_ text: String, after previous: StepDraft?) -> StepDraft {
        let lower = text.lowercased()
        let minutes = minutesMentioned(in: lower) ?? 5
        let handsOff = ["simmer", "bake", "roast", "rest", "marinate", "boil", "rice cooker", "chill", "soak", "steam"].contains { lower.contains($0) }
        return StepDraft(
            text: text.capitalizedFirst,
            durationMin: minutes,
            activeMin: handsOff ? min(2, minutes) : minutes,
            equipment: equipment(for: lower),
            dependsOn: previous.map { [$0.id] } ?? []
        )
    }

    /// "for 45 minutes", "1 hour", "10-15 min" (takes the larger number).
    static func minutesMentioned(in text: String) -> Int? {
        let pattern = /(\d+)(?:\s*[-–]\s*(\d+))?\s*(hours?|hrs?|minutes?|mins?)\b/
        guard let match = text.firstMatch(of: pattern) else { return nil }
        let low = Int(match.output.1) ?? 0
        let high = match.output.2.flatMap { Int($0) } ?? low
        let value = max(low, high)
        return match.output.3.hasPrefix("h") ? value * 60 : value
    }

    static func equipment(for text: String) -> EquipmentKind? {
        if text.contains("rice cooker") { return .riceCooker }
        if text.contains("oven") || text.contains("bake") || text.contains("roast") { return .oven }
        if text.contains("microwave") { return .microwave }
        if text.contains("steam") { return .steamer }
        if text.contains("wok") || text.contains("stir-fry") || text.contains("stir fry") { return .wok }
        if ["fry", "sear", "simmer", "boil", "sauté", "saute", "pan", "pot"].contains(where: { text.contains($0) }) { return .burner }
        return nil
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
