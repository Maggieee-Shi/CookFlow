import CookFlowCore
import Foundation

/// Turns what the model generated into a valid, editable draft.
enum RecipeDraftMapper {
    static func draft(from generated: GeneratedDish, steps: [GeneratedStep], stages: [Stage], source: RecipeSource) -> RecipeDraft {
        RecipeDraft(
            title: clean(generated.title),
            emoji: firstEmoji(generated.emoji) ?? RecipeCover.fallbackEmoji,
            servings: min(max(generated.servings, 1), 24),
            source: source,
            ingredients: generated.ingredients.map(\.item).compactMap(mapIngredient),
            steps: mapSteps(steps, stages: stages),
            isAIDraft: true,
            allergens: normalizedAllergens(generated.allergens)
        )
    }

    /// The author's recipe with their words untouched. The model only sorted the
    /// ingredient lines and timed the steps; where it skipped one, the plain reader fills in.
    static func draft(from source: SourceRecipe, ingredients: GeneratedIngredientList?, timings: [GeneratedTiming]) -> RecipeDraft {
        var draft = PlainTextRecipeParser.draft(from: source)
        if let ingredients {
            draft.emoji = firstEmoji(ingredients.dishEmoji) ?? RecipeCover.fallbackEmoji
            draft.allergens = normalizedAllergens(ingredients.allergens)
            let mapped = ingredients.ingredients.compactMap(mapIngredient)
            // Chinese lines put name and amount apart clearly enough to read without the
            // model, which tends to drop or invent some.
            let isChinese = OnDeviceRecipeGenerator.dominantLanguage(source.ingredients.joined(separator: "\n"))?.hasPrefix("zh") ?? false
            if mapped.count == source.ingredients.count, !isChinese { draft.ingredients = mapped }
        }
        // The same time for every step is the model not trying; the words say more.
        let isLazy = timings.count >= 3 && Set(timings.map(\.minutes)).count == 1
        let timed = mapSteps(source.steps, timings: isLazy ? [] : timings)
        if timed.count == draft.steps.count { draft.steps = timed }
        return draft
    }

    static func mapIngredient(_ g: GeneratedIngredient) -> IngredientDraft? {
        let name = g.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let unit = unit(g.unit.trimmingCharacters(in: .whitespacesAndNewlines), for: name)
        return IngredientDraft(
            name: name,
            emoji: firstEmoji(g.emoji) ?? "",
            quantity: g.quantity.isFinite ? max(g.quantity, 0) : 0,
            unit: unit.isEmpty ? nil : unit,
            category: aisle(g.aisle),
            isOptional: g.optional
        )
    }

    /// The model writes "鸡蛋 2 pieces"; next to a Chinese name the unit is Chinese too.
    private static func unit(_ unit: String, for name: String) -> String {
        guard name.contains(/\p{Han}/) else { return unit }
        let word = unit.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return chineseUnits[word] ?? (word.hasSuffix("s") ? chineseUnits[String(word.dropLast())] : nil) ?? unit
    }

    private static let chineseUnits = [
        "tablespoon": "大勺", "tbsp": "大勺", "teaspoon": "小勺", "tsp": "小勺", "cup": "杯", "piece": "个", "whole": "个", "clove": "瓣", "slice": "片",
        "stalk": "根", "stick": "根", "bunch": "把", "handful": "把", "pinch": "撮", "can": "罐", "pack": "包", "packet": "包", "bowl": "碗", "gram": "g", "milliliter": "ml",
    ]

    /// Written steps keep the outline's order and timing, unless the step states its own time.
    static func mapSteps(_ generated: [GeneratedStep], stages: [Stage]) -> [StepDraft] {
        var drafts: [StepDraft] = []
        var chain: [UUID] = []
        for (g, stage) in zip(generated, stages) {
            let text = clean(g.text)
            guard !text.isEmpty else { continue }
            var minutes = stage.minutes
            if !stage.isAhead, let said = StepTimeReader.minutes(in: text) { minutes = StepTimeReader.reconcile(guess: minutes, said: said) }
            let id = UUID()
            // A step alongside the last one waits for what that one waited for; the next step waits for both.
            let after = stage.alongside ? (drafts.last?.dependsOn ?? []) : chain
            chain = stage.alongside ? chain + [id] : [id]
            drafts.append(StepDraft(
                id: id, text: text, durationMin: minutes,
                activeMin: stage.hands == stage.minutes ? minutes : min(stage.hands, minutes),
                equipment: stage.gear, dependsOn: after, canHoldMin: stage.canWait,
                doneWhen: clean(g.doneWhen), why: stage.why.isEmpty ? "" : clean(g.why),
                isAhead: stage.isAhead, quickText: stage.isAhead ? clean(g.quickVersion) : "", quickMinutes: stage.isAhead ? stage.quickMinutes : 0
            ))
        }
        return drafts
    }

    /// Joins an author's steps with their timing. Clamps the timing and keeps only
    /// dependencies on earlier steps, so the result can never contain a loop or a reference
    /// to a step that doesn't exist. A step that continues from the previous one waits for
    /// it, and a step the model gave no timing for is read from its own words.
    static func mapSteps(_ texts: [String], timings: [GeneratedTiming]) -> [StepDraft] {
        let byNumber = Dictionary(timings.map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = texts.map(clean).enumerated().filter { !$0.element.isEmpty }
        let ids = Dictionary(uniqueKeysWithValues: kept.map { ($0.offset + 1, UUID()) })
        var drafts: [StepDraft] = []
        for (offset, text) in kept {
            let number = offset + 1
            guard let id = ids[number] else { continue }
            let plain = PlainTextRecipeParser.draft(from: SourceRecipe(title: "", ingredients: [], steps: [text])).steps.first
            let timing = byNumber[number]
            var duration = timing.map { fixSeconds($0.minutes, text: text) } ?? plain?.durationMin ?? 5
            if let said = StepTimeReader.minutes(in: text) { duration = StepTimeReader.reconcile(guess: duration, said: said) }
            duration = min(max(duration, 1), 1440)
            var earlier = Set((timing?.after ?? []).filter { $0 >= 1 && $0 < number && ids[$0] != nil })
            if timing?.continuesFromPreviousStep ?? true, let previous = ids.keys.filter({ $0 < number }).max() { earlier.insert(previous) }
            let hands = timing?.handsOnMinutes ?? plain?.activeMin ?? duration
            drafts.append(StepDraft(
                id: id, text: text, durationMin: duration, activeMin: min(max(hands, 0), duration),
                equipment: timing.map { equipment($0.equipment) } ?? plain?.equipment,
                dependsOn: earlier.sorted().compactMap { ids[$0] },
                canHoldMin: min(max(timing?.canWaitMinutes ?? 0, 0), 240)
            ))
        }
        return PlainTextRecipeParser.markingAhead(drafts)
    }

    private static func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The model sometimes copies "30 seconds" as 30 minutes. If the text gives the same
    /// number in seconds, use the minutes it really is.
    static func fixSeconds(_ minutes: Int, text: String) -> Int {
        let pattern = /(\d+)\s*(?:seconds|second|secs|sec)\b/.ignoresCase()
        for match in text.matches(of: pattern) {
            if let seconds = Int(match.output.1), seconds == minutes {
                return max(Int((Double(seconds) / 60).rounded(.up)), 1)
            }
        }
        return minutes
    }

    static func aisle(_ a: GeneratedAisle) -> AisleSection {
        switch a {
        case .produce: .produce
        case .meat: .meat
        case .dairy: .dairy
        case .pantry: .pantry
        case .frozen: .frozen
        case .other: .other
        }
    }

    static func equipment(_ e: GeneratedEquipment) -> EquipmentKind? {
        switch e {
        case .none: nil
        case .burner: .burner
        case .oven: .oven
        case .riceCooker: .riceCooker
        case .steamer: .steamer
        case .wok: .wok
        case .microwave: .microwave
        }
    }

    /// The first emoji in `text`, or nil if it has none.
    static func firstEmoji(_ text: String) -> String? {
        text.first { char in
            char.unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x238C) }
        }.map(String.init)
    }

    static func normalizedAllergens(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.compactMap { raw in
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !value.isEmpty, !["none", "n/a"].contains(value), seen.insert(value).inserted else { return nil }
            return value
        }
    }
}
