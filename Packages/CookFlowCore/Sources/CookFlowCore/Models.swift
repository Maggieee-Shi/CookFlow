import Foundation
import SwiftData

// CloudKit rules for every model here: no unique attributes, every attribute has a
// default or is optional, every relationship is optional and has an inverse.
// CloudKit doesn't keep array order, so ordered children carry an `order` field.
// Enums are stored as raw strings so a newer app's values never break an older one.

/// A saved recipe. Owns its ingredients and steps.
@Model
public final class Recipe {
    /// Stable id; the scheduler uses it as the dish id.
    public var id: UUID = UUID()
    public var title: String = ""
    /// The dish's emoji, shown as its cover until there is a photo. Picked by the
    /// on-device model when it drafts the recipe; the user can change it.
    public var emoji: String = RecipeCover.fallbackEmoji
    /// The photo the recipe was captured from, if any.
    @Attribute(.externalStorage) public var photo: Data?
    public var servings: Int = 2
    public var tags: [String] = []
    public var sourceRaw: String = RecipeSource.text.rawValue
    public var notes: String = ""
    public var createdAt: Date = Date()
    /// The page the recipe came from, to credit it and open it again.
    public var sourceURL: String?
    /// The site's name, like "Serious Eats"; empty when it didn't come from a page.
    public var sourceName: String = ""
    /// Other names to find it by, in other languages: "鸡肉炒饭" for Chicken fried rice.
    public var searchNames: [String] = []

    @Relationship(deleteRule: .cascade, inverse: \Ingredient.recipe)
    public var ingredients: [Ingredient]? = []
    @Relationship(deleteRule: .cascade, inverse: \Step.recipe)
    public var steps: [Step]? = []
    @Relationship(inverse: \CookSession.recipes)
    public var cookSessions: [CookSession]? = []
    /// The cook photo the user picked as this dish's cover.
    public var coverPhoto: CookPhoto?

    public init(
        title: String,
        emoji: String = RecipeCover.fallbackEmoji,
        servings: Int = 2,
        tags: [String] = [],
        source: RecipeSource = .text,
        notes: String = "",
        createdAt: Date = Date()
    ) {
        self.title = title
        self.emoji = emoji
        self.servings = servings
        self.tags = tags
        self.sourceRaw = source.rawValue
        self.notes = notes
        self.createdAt = createdAt
    }

    public var source: RecipeSource {
        get { RecipeSource(rawValue: sourceRaw) ?? .text }
        set { sourceRaw = newValue.rawValue }
    }

    public var orderedIngredients: [Ingredient] {
        (ingredients ?? []).sorted { $0.order < $1.order }
    }

    public var orderedSteps: [Step] {
        (steps ?? []).sorted { $0.order < $1.order }
    }

    /// What every screen shows for this dish: its cook photo, else the capture photo,
    /// else the emoji. Saving a photo after cooking makes it the cover of the dishes
    /// the cook ticked, so the cover is the latest photo picked for this dish; a photo
    /// from a meal where this dish was unticked never becomes its cover.
    public var cover: RecipeCover {
        RecipeCover.resolve(chosen: coverPhoto?.image, latestCook: nil, capture: photo, emoji: emoji)
    }

    /// Finished cooks of this dish, newest first.
    public var finishedCooks: [CookSession] {
        (cookSessions ?? []).filter { $0.status == .finished }.sorted { $0.createdAt > $1.createdAt }
    }

    /// Photos from every cook of this dish, newest first.
    public var cookPhotos: [CookPhoto] {
        (cookSessions ?? []).flatMap { $0.photos ?? [] }.sorted { $0.takenAt > $1.takenAt }
    }
}

/// One ingredient line. Units are normalised for merging in the Shopping package.
@Model
public final class Ingredient {
    public var order: Int = 0
    public var name: String = ""
    /// Emoji sticker for the ingredient (🥩, 🧄…). Picked by the on-device model; empty
    /// shows a generic spoon.
    public var emoji: String = ""
    public var quantity: Double = 0
    /// e.g. "g", "ml", "tbsp"; nil for a count ("2 eggs").
    public var unit: String?
    public var categoryRaw: String = AisleSection.other.rawValue
    public var isOptional: Bool = false
    /// What to use when it's missing, checked for this recipe. Best first.
    public var swaps: [IngredientSwap] = []
    /// What this recipe always uses instead: one swap, or none. An array because CloudKit
    /// stores lists of values, and the original stays so the cook can go back to it.
    public var replacement: [IngredientSwap] = []
    public var recipe: Recipe?

    public init(order: Int, name: String, emoji: String = "", quantity: Double, unit: String?, category: AisleSection, isOptional: Bool = false) {
        self.order = order
        self.name = name
        self.emoji = emoji
        self.quantity = quantity
        self.unit = unit
        self.categoryRaw = category.rawValue
        self.isOptional = isOptional
    }

    public var category: AisleSection {
        get { AisleSection(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    /// The emoji to show; a spoon when none was picked.
    public var displayEmoji: String {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "🥄" : trimmed
    }
}

/// One recipe step, with the timing and equipment the scheduler needs.
@Model
public final class Step {
    /// Stable id; the scheduler uses it as the step id.
    public var id: UUID = UUID()
    public var order: Int = 0
    public var text: String = ""
    public var durationMin: Int = 1
    /// Hands-on minutes, at the start of the step.
    public var activeMin: Int = 0
    public var equipmentRaw: String?
    /// How long the result can wait before serving; matters for a dish's last step.
    public var canHoldMin: Int = 0
    /// What the cook sees, hears or measures when the step is done.
    public var doneWhen: String = ""
    /// The mistake the step prevents; empty when there is nothing special about it.
    public var why: String = ""
    /// Work for hours before or the night before. Kept out of the meal's timeline.
    public var isAhead: Bool = false
    /// A shorter way to do an ahead step on the day; empty if there is none.
    public var quickText: String = ""
    public var quickMinutes: Int = 0
    public var recipe: Recipe?

    @Relationship(inverse: \Step.dependents)
    public var dependsOn: [Step]? = []
    public var dependents: [Step]? = []

    public init(
        order: Int,
        text: String,
        durationMin: Int,
        activeMin: Int = 0,
        equipment: EquipmentKind? = nil,
        canHoldMin: Int = 0
    ) {
        self.order = order
        self.text = text
        self.durationMin = durationMin
        self.activeMin = activeMin
        self.equipmentRaw = equipment?.rawValue
        self.canHoldMin = canHoldMin
    }

    public var equipment: EquipmentKind? {
        get { equipmentRaw.flatMap(EquipmentKind.init(rawValue:)) }
        set { equipmentRaw = newValue?.rawValue }
    }
}

/// How many of one kind of equipment the kitchen has. Set at onboarding.
@Model
public final class Equipment {
    public var kindRaw: String = EquipmentKind.burner.rawValue
    public var count: Int = 0

    public init(kind: EquipmentKind, count: Int) {
        self.kindRaw = kind.rawValue
        self.count = count
    }

    /// nil if the stored kind is one this version doesn't know.
    public var kind: EquipmentKind? {
        get { EquipmentKind(rawValue: kindRaw) }
        set { kindRaw = newValue?.rawValue ?? kindRaw }
    }
}

/// Something the user keeps at home; staples are pre-ticked on the shopping list.
@Model
public final class PantryItem {
    public var name: String = ""
    public var alwaysHave: Bool = false
    public var lastConfirmed: Date?

    public init(name: String, alwaysHave: Bool = false, lastConfirmed: Date? = nil) {
        self.name = name
        self.alwaysHave = alwaysHave
        self.lastConfirmed = lastConfirmed
    }
}

/// A cooking session, saved so a cook can resume after the app closes.
@Model
public final class CookSession {
    public var id: UUID = UUID()
    public var recipes: [Recipe]? = []
    public var servingsByRecipe: [RecipeServings] = []
    /// nil means "start now".
    public var targetServeAt: Date?
    public var plan: [PlannedStep] = []
    public var progress: [StepProgress] = []
    public var statusRaw: String = CookSessionStatus.planned.rawValue
    public var createdAt: Date = Date()
    /// Name keys (`UnitNormalizer.nameKey`) of the ingredients the cook ticked to buy.
    public var itemsToBuy: [String] = []
    /// Ingredients replaced for this meal only.
    public var swaps: [MealSwap] = []
    /// What the cook decided about steps that should be done ahead.
    public var aheadChoices: [AheadChoice] = []
    /// The "start cooking" reminder in Apple Reminders, if one was asked for.
    public var startReminderID: String?
    /// One line on how it turned out, for the diary.
    public var note: String = ""
    @Relationship(deleteRule: .cascade, inverse: \CookPhoto.session)
    public var photos: [CookPhoto]? = []

    public init(targetServeAt: Date?, createdAt: Date = Date()) {
        self.targetServeAt = targetServeAt
        self.createdAt = createdAt
    }

    public var status: CookSessionStatus {
        get { CookSessionStatus(rawValue: statusRaw) ?? .planned }
        set { statusRaw = newValue.rawValue }
    }

    /// Servings chosen for `recipe`, or the recipe's own servings if none were set.
    public func servings(for recipe: Recipe) -> Int {
        servingsByRecipe.first { $0.recipeID == recipe.id }?.servings ?? recipe.servings
    }

    public func setServings(_ servings: Int, for recipe: Recipe) {
        servingsByRecipe.removeAll { $0.recipeID == recipe.id }
        servingsByRecipe.append(RecipeServings(recipeID: recipe.id, servings: servings))
    }

    public func markStarted(_ stepID: UUID, at date: Date) {
        update(stepID) { $0.startedAt = date }
    }

    public func markFinished(_ stepID: UUID, at date: Date) {
        update(stepID) { $0.finishedAt = date }
    }

    /// Adds minutes to (or takes them off) a step's own time.
    public func adjust(_ stepID: UUID, byMinutes minutes: Int) {
        update(stepID) { $0.adjustedMinutes = ($0.adjustedMinutes ?? 0) + minutes }
    }

    /// Step id → finish time, for the scheduler's `replan`.
    public var finished: [UUID: Date] {
        Dictionary(progress.compactMap { p in p.finishedAt.map { (p.stepID, $0) } }, uniquingKeysWith: max)
    }

    /// Step id → start time of steps started but not finished, for `replan`.
    public var inProgress: [UUID: Date] {
        Dictionary(
            progress.compactMap { p in p.finishedAt == nil ? p.startedAt.map { (p.stepID, $0) } : nil },
            uniquingKeysWith: max
        )
    }

    private func update(_ stepID: UUID, _ change: (inout StepProgress) -> Void) {
        var entry = progress.first { $0.stepID == stepID } ?? StepProgress(stepID: stepID, startedAt: nil, finishedAt: nil)
        change(&entry)
        progress.removeAll { $0.stepID == stepID }
        progress.append(entry)
    }
}


/// A photo taken after cooking. It goes in the diary with its session and can be
/// the cover of the dishes the user picked.
@Model
public final class CookPhoto {
    public var id: UUID = UUID()
    /// JPEG, downscaled to about 2048 px before saving so iCloud storage stays small.
    @Attribute(.externalStorage) public var image: Data?
    public var takenAt: Date = Date()
    public var session: CookSession?
    /// The dishes this photo is the cover of.
    @Relationship(inverse: \Recipe.coverPhoto)
    public var coverFor: [Recipe]? = []

    public init(image: Data, takenAt: Date = Date()) {
        self.image = image
        self.takenAt = takenAt
    }
}
