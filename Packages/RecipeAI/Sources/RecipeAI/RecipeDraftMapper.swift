import CookFlowCore
import Foundation

/// Turns what the model generated into a valid, editable draft.
enum RecipeDraftMapper {
    static func draft(from generated: GeneratedRecipe, source: RecipeSource, photo: Data? = nil) -> RecipeDraft {
        let steps = mapSteps(generated.steps)
        return RecipeDraft(
            title: generated.title.trimmingCharacters(in: .whitespacesAndNewlines),
            emoji: firstEmoji(generated.emoji) ?? RecipeCover.fallbackEmoji,
            servings: min(max(generated.servings, 1), 24),
            source: source,
            ingredients: generated.ingredients.compactMap(mapIngredient),
            steps: steps,
            isAIDraft: true,
            allergens: normalizedAllergens(generated.allergens),
            photo: photo
        )
    }

    static func mapIngredient(_ g: GeneratedIngredient) -> IngredientDraft? {
        let name = g.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let unit = g.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        return IngredientDraft(
            name: name,
            emoji: firstEmoji(g.emoji) ?? "",
            quantity: g.quantity.isFinite ? max(g.quantity, 0) : 0,
            unit: unit.isEmpty ? nil : unit,
            category: aisle(g.aisle),
            isOptional: g.optional
        )
    }

    /// Clamps timing and keeps only dependencies on earlier steps, so the result can
    /// never contain a loop or a reference to a step that doesn't exist. A step that
    /// continues from the previous one waits for it.
    static func mapSteps(_ generated: [GeneratedStep]) -> [StepDraft] {
        let kept = generated.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let ids = kept.map { _ in UUID() }
        return kept.enumerated().map { index, g in
            let duration = min(max(fixSeconds(g.minutes, text: g.text), 1), 600)
            var earlier = Set(g.after.filter { $0 >= 1 && $0 <= index })
            if g.continuesFromPreviousStep, index > 0 { earlier.insert(index) }  // step numbers are 1-based
            return StepDraft(
                id: ids[index],
                text: g.text.trimmingCharacters(in: .whitespacesAndNewlines),
                durationMin: duration,
                activeMin: min(max(g.handsOnMinutes, 0), duration),
                equipment: equipment(g.equipment),
                dependsOn: earlier.sorted().map { ids[$0 - 1] },
                canHoldMin: min(max(g.canWaitMinutes, 0), 240)
            )
        }
    }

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
