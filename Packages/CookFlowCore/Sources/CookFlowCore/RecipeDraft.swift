import Foundation
import SwiftData

/// An editable copy of a recipe. The editor changes a draft and only writes it to
/// SwiftData on Save; the on-device model produces drafts from photos and text.
public struct RecipeDraft: Sendable, Hashable {
    public var title: String
    public var emoji: String
    public var servings: Int
    public var notes: String
    public var source: RecipeSource
    public var ingredients: [IngredientDraft]
    public var steps: [StepDraft]
    /// Drafted by the on-device model and not yet reviewed.
    public var isAIDraft: Bool
    /// Allergens the model noticed, shown on the review screen ("soy", "wheat").
    public var allergens: [String]
    /// The photo the recipe was captured from, if any.
    public var photo: Data?
    /// The page it came from.
    public var sourceURL: String?
    public var sourceName: String
    public var searchNames: [String]

    public init(
        title: String, emoji: String = RecipeCover.fallbackEmoji, servings: Int = 2, notes: String = "",
        source: RecipeSource = .text, ingredients: [IngredientDraft] = [], steps: [StepDraft] = [],
        isAIDraft: Bool = false, allergens: [String] = [], photo: Data? = nil,
        sourceURL: String? = nil, sourceName: String = "", searchNames: [String] = []
    ) {
        self.title = title
        self.emoji = emoji
        self.servings = servings
        self.notes = notes
        self.source = source
        self.ingredients = ingredients
        self.steps = steps
        self.isAIDraft = isAIDraft
        self.allergens = allergens
        self.photo = photo
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.searchNames = searchNames
    }

    /// A new recipe typed by hand.
    public static func blank() -> RecipeDraft {
        RecipeDraft(title: "", ingredients: [], steps: [])
    }

    @MainActor
    public init(recipe: Recipe) {
        self.init(
            title: recipe.title, emoji: recipe.emoji, servings: recipe.servings, notes: recipe.notes,
            source: recipe.source,
            ingredients: recipe.orderedIngredients.map { i in
                IngredientDraft(name: i.name, emoji: i.emoji, quantity: i.quantity, unit: i.unit, category: i.category, isOptional: i.isOptional, swaps: i.swaps, replacement: i.replacement)
            },
            steps: recipe.orderedSteps.map { s in
                StepDraft(
                    id: s.id, text: s.text, durationMin: s.durationMin, activeMin: s.activeMin, equipment: s.equipment,
                    dependsOn: (s.dependsOn ?? []).map(\.id), canHoldMin: s.canHoldMin,
                    doneWhen: s.doneWhen, why: s.why, isAhead: s.isAhead, quickText: s.quickText, quickMinutes: s.quickMinutes
                )
            },
            photo: recipe.photo, sourceURL: recipe.sourceURL, sourceName: recipe.sourceName, searchNames: recipe.searchNames
        )
    }

    /// Writes the draft to `recipe` (or a new recipe) and saves. Ingredients with a blank
    /// name are dropped; dependencies on steps that no longer exist are dropped.
    @MainActor
    @discardableResult
    public func save(into context: ModelContext, updating existing: Recipe?) throws -> Recipe {
        let recipe = existing ?? {
            let r = Recipe(title: "")
            context.insert(r)
            return r
        }()
        recipe.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.emoji = emoji
        recipe.servings = max(servings, 1)
        recipe.notes = notes
        recipe.source = source
        if let photo { recipe.photo = photo }
        recipe.sourceURL = sourceURL
        recipe.sourceName = sourceName
        recipe.searchNames = searchNames

        for old in recipe.ingredients ?? [] { context.delete(old) }
        let keptIngredients = ingredients.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        recipe.ingredients = keptIngredients.enumerated().map { index, d in
            let ingredient = Ingredient(order: index, name: d.name.trimmingCharacters(in: .whitespaces), emoji: d.emoji, quantity: d.quantity,
                                        unit: d.unit, category: d.category, isOptional: d.isOptional)
            ingredient.swaps = d.swaps
            ingredient.replacement = d.replacement
            return ingredient
        }

        // Keep Step objects whose id survives so references from cook sessions stay valid.
        var byID = Dictionary(uniqueKeysWithValues: (recipe.steps ?? []).map { ($0.id, $0) })
        let keptIDs = Set(steps.map(\.id))
        for (id, old) in byID where !keptIDs.contains(id) {
            context.delete(old)
            byID[id] = nil
        }
        var models: [Step] = []
        for (index, d) in steps.enumerated() {
            let step = byID[d.id] ?? {
                let s = Step(order: index, text: "", durationMin: 1)
                s.id = d.id
                return s
            }()
            step.order = index
            step.text = d.text.trimmingCharacters(in: .whitespacesAndNewlines)
            step.durationMin = d.durationMin
            step.activeMin = d.activeMin
            step.equipment = d.equipment
            step.canHoldMin = d.canHoldMin
            step.doneWhen = d.doneWhen.trimmingCharacters(in: .whitespacesAndNewlines)
            step.why = d.why.trimmingCharacters(in: .whitespacesAndNewlines)
            step.isAhead = d.isAhead
            step.quickText = d.isAhead ? d.quickText.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            step.quickMinutes = step.quickText.isEmpty ? 0 : d.quickMinutes > 0 ? d.quickMinutes : PlainTextRecipeParser.minutesMentioned(in: d.quickText.lowercased()) ?? 45
            models.append(step)
        }
        recipe.steps = models
        let modelByID = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
        for (d, step) in zip(steps, models) {
            step.dependsOn = d.dependsOn.compactMap { modelByID[$0] }.filter { $0 !== step }
        }
        try context.save()
        return recipe
    }
}

public struct IngredientDraft: Identifiable, Sendable, Hashable {
    public var id: UUID
    public var name: String
    public var emoji: String
    public var quantity: Double
    public var unit: String?
    public var category: AisleSection
    public var isOptional: Bool
    public var swaps: [IngredientSwap]
    public var replacement: [IngredientSwap]

    public init(id: UUID = UUID(), name: String, emoji: String = "", quantity: Double, unit: String?,
                category: AisleSection = .other, isOptional: Bool = false, swaps: [IngredientSwap] = [], replacement: [IngredientSwap] = []) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.quantity = quantity
        self.unit = unit
        self.category = category
        self.isOptional = isOptional
        self.swaps = swaps
        self.replacement = replacement
    }

    /// The amount as the editor shows it: "600 g", "1½ tbsp".
    public var amountText: String {
        get { AmountFormatter.format(quantity: quantity, unit: unit, scale: 1) }
        set {
            let parsed = AmountParser.parse(newValue)
            quantity = parsed.quantity
            unit = parsed.unit
        }
    }
}

public struct StepDraft: Identifiable, Sendable, Hashable {
    public var id: UUID
    public var text: String
    public var durationMin: Int
    public var activeMin: Int
    public var equipment: EquipmentKind?
    public var dependsOn: [UUID]
    public var canHoldMin: Int
    public var doneWhen: String
    public var why: String
    public var isAhead: Bool
    public var quickText: String
    public var quickMinutes: Int

    public init(id: UUID = UUID(), text: String, durationMin: Int, activeMin: Int = 0, equipment: EquipmentKind? = nil,
                dependsOn: [UUID] = [], canHoldMin: Int = 0,
                doneWhen: String = "", why: String = "", isAhead: Bool = false, quickText: String = "", quickMinutes: Int = 0) {
        self.id = id
        self.text = text
        self.durationMin = durationMin
        self.activeMin = activeMin
        self.equipment = equipment
        self.dependsOn = dependsOn
        self.canHoldMin = canHoldMin
        self.doneWhen = doneWhen
        self.why = why
        self.isAhead = isAhead
        self.quickText = quickText
        self.quickMinutes = quickMinutes
    }
}
