import Foundation

/// Reads a pasted recipe line by line, without AI, so pasting works on every iPhone.
/// The result is a draft for the user to review: the first line is the title, lines
/// that start with an amount are ingredients, numbered lines are steps.
public enum PlainTextRecipeParser {
    static let units: Set<String> = [
        "g", "kg", "mg", "ml", "l", "cl", "dl", "tbsp", "tsp", "cup", "cups", "oz", "lb",
        "clove", "cloves", "slice", "slices", "piece", "pieces", "can", "cans", "pinch", "bunch", "stalk", "stalks", "sprig", "sprigs",
    ]
    private static let ingredientHeaders = [
        "ingredients", "ingredient", "you'll need", "you will need", "食材", "材料", "用料", "原料", "재료", "nguyên liệu",
        "ingredientes", "ingrédients", "zutaten", "ingredienti",
    ]
    private static let stepHeaders = [
        "method", "steps", "directions", "instructions", "preparation", "做法", "步骤", "步驟", "作り方", "手順", "만드는 법", "조리 순서",
        "cách làm", "preparación", "elaboración", "instrucciones", "préparation", "étapes", "zubereitung", "anleitung",
        "procedimento", "preparazione", "modo de preparo", "preparação",
    ]

    public enum Heading: Sendable { case ingredients, steps }

    /// Whether a line is only a heading like "Ingredients:" or "做法", in any of the app's languages.
    public static func heading(_ line: String) -> Heading? {
        let plain = line.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ":：# *【】"))
        return ingredientHeaders.contains(plain) ? .ingredients : stepHeaders.contains(plain) ? .steps : nil
    }

    /// "1. Cut the pork" → "Cut the pork".
    public static func withoutStepNumber(_ line: String) -> String { stripStepNumber(line) ?? line }

    public static func parse(_ text: String) -> RecipeDraft {
        var lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var draft = RecipeDraft(title: "", servings: servings(in: text) ?? 2, source: .text, isAIDraft: true)
        guard !lines.isEmpty else { return draft }
        draft.title = lines.removeFirst().trimmingCharacters(in: CharacterSet(charactersIn: "#*: ")).replacingOccurrences(of: "Recipe:", with: "").trimmingCharacters(in: .whitespaces)

        enum Mode { case unknown, ingredients, steps }
        var mode = Mode.unknown
        var steps: [StepDraft] = []
        for line in lines {
            if let heading = heading(line) { mode = heading == .steps ? .steps : .ingredients; continue }
            if mode == .unknown, line.count < 30, servings(in: line) != nil { continue }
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
        draft.steps = markingAhead(steps)
        return draft
    }

    // MARK: Ingredients

    /// "1½ lbs. (700 grams) chicken thighs, diced" → 1½ lb chicken thighs, diced. Of a
    /// range ("½ to 1 teaspoon") the larger amount is kept, so there's enough to buy.
    static func ingredient(_ line: String) -> IngredientDraft {
        if let chinese = ChineseIngredientLine.parse(line) { return chinese }
        let optional = line.lowercased().contains("optional")
        var tokens = withoutBrackets(line).split(separator: " ").map(String.init)
        var quantity = takeNumber(&tokens)
        if quantity > 0, tokens.count > 1, ["to", "or", "-", "–"].contains(tokens[0].lowercased()) {
            var rest = Array(tokens.dropFirst())
            let upper = takeNumber(&rest)
            if upper > 0 { (quantity, tokens) = (max(quantity, upper), rest) }
        }
        var unit: String?
        // "600g pork" (number glued to unit)
        if quantity == 0, let first = tokens.first {
            let glued = AmountParser.parse(first)
            if glued.quantity > 0, let known = glued.unit.flatMap(knownUnit) {
                (quantity, unit) = (glued.quantity, known)
                tokens.removeFirst()
            }
        }
        if quantity > 0, unit == nil, let known = tokens.first.flatMap(knownUnit) {
            unit = known
            tokens.removeFirst()
        }
        if unit != nil, tokens.first?.lowercased() == "of" { tokens.removeFirst() }
        let name = tokens.joined(separator: " ")
            .replacingOccurrences(of: ", optional", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: CharacterSet(charactersIn: ",;. "))
        return IngredientDraft(name: name.capitalizedFirst, quantity: quantity, unit: unit, isOptional: optional)
    }

    /// "2", "1 ½" or "2-3" from the front; 0 if there is no number.
    private static func takeNumber(_ tokens: inout [String]) -> Double {
        var total = 0.0
        while let first = tokens.first {
            let ends = first.split(whereSeparator: { "-–".contains($0) }).map { AmountParser.parse(String($0)) }
            guard !ends.isEmpty, ends.allSatisfy({ $0.quantity > 0 && $0.unit == nil }) else { break }
            total += ends.map(\.quantity).max() ?? 0
            tokens.removeFirst()
        }
        return total
    }

    /// The unit a word is, spelled the short way: "teaspoons" → "tsp", "lbs." → "lb".
    private static func knownUnit(_ word: String) -> String? {
        let plain = word.trimmingCharacters(in: .punctuationCharacters)
        if units.contains(plain.lowercased()) { return plain }
        return UnitNormalizer.knownUnit(plain)
    }

    /// Notes and second amounts in brackets don't belong in a name: "((hung curd))", "(120 ml)".
    private static func withoutBrackets(_ line: String) -> String {
        var depth = 0
        let kept = line.filter { character in
            if "(（".contains(character) { depth += 1; return false }
            if ")）".contains(character) { depth = max(depth - 1, 0); return false }
            return depth == 0
        }
        // An opening bracket that never closes would swallow the rest.
        return depth == 0 && !kept.trimmingCharacters(in: .whitespaces).isEmpty ? kept : line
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
        let pattern = /^(?:step\s*)?(\d{1,2})\s*[.):\-、．）：]\s*(.+)$/.ignoresCase()
        guard let match = line.wholeMatch(of: pattern) else { return nil }
        return String(match.output.2)
    }

    static func step(_ text: String, after previous: StepDraft?) -> StepDraft {
        if let chinese = ChineseStep.read(text) {
            return StepDraft(text: text, durationMin: chinese.minutes, activeMin: chinese.hands, equipment: chinese.equipment, dependsOn: previous.map { [$0.id] } ?? [])
        }
        let lower = text.lowercased()
        let minutes = minutesMentioned(in: lower) ?? (lower.contains("overnight") ? 480 : 5)
        let handsOff = ["simmer", "bake", "roast", "rest", "marinate", "boil", "rice cooker", "chill", "soak", "steam", "refrigerat", "fridge", "overnight", "freez", "let sit", "set aside"].contains { lower.contains($0) }
        return StepDraft(
            text: text.capitalizedFirst,
            durationMin: minutes,
            activeMin: handsOff ? min(2, minutes) : minutes,
            equipment: equipment(for: lower),
            dependsOn: previous.map { [$0.id] } ?? []
        )
    }

    /// Hours of waiting without heat, like an overnight marinade, is work for the day
    /// before, and so is everything it waits for. A slow oven or pot is not.
    public static func markingAhead(_ steps: [StepDraft]) -> [StepDraft] {
        var steps = steps
        var ahead = Set(steps.filter { $0.durationMin >= 240 && $0.equipment == nil && $0.activeMin <= 60 }.map(\.id))
        for step in steps.reversed() where ahead.contains(step.id) { ahead.formUnion(step.dependsOn) }
        // Nothing would be left for the day itself.
        guard ahead.count < steps.count else { return steps }
        for index in steps.indices { steps[index].isAhead = ahead.contains(steps[index].id) }
        return steps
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
        // Whole words: "potatoes" isn't a pot, "expand" isn't a pan.
        if text.contains(/\b(?:(?:deep-|pan-)?fry(?:ing)?|fries|fried|sear(?:ing|ed)?|simmer(?:ing|ed)?|boil(?:ing|ed)?|saut[ée](?:ing|ed)?|(?:sauce|frying )?pans?|skillet|pots?)\b/) { return .burner }
        return nil
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
