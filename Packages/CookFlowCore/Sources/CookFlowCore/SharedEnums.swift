import Foundation

/// Where a recipe came from.
public enum RecipeSource: String, Sendable, Hashable, Codable, CaseIterable {
    case photo, menu, text, link
    /// Written by the on-device model from a dish name, and one that ships with CookFlow.
    case ai, starter
}

/// The shop aisle an ingredient sits in; groups the grocery list.
public enum AisleSection: String, Sendable, Hashable, Codable, CaseIterable {
    case produce, meat, dairy, pantry, frozen, other
}

/// Where a cook session is.
public enum CookSessionStatus: String, Sendable, Hashable, Codable, CaseIterable {
    case planned, cooking, finished, abandoned
}

/// One step's place in a saved plan. Mirrors the scheduler's `ScheduledStep`, which
/// lives in a package CookFlowCore can't import.
public struct PlannedStep: Sendable, Hashable, Codable {
    public var stepID: UUID
    public var start: Date
    public var end: Date
    public var equipmentUnit: Int?

    public init(stepID: UUID, start: Date, end: Date, equipmentUnit: Int?) {
        self.stepID = stepID
        self.start = start
        self.end = end
        self.equipmentUnit = equipmentUnit
    }
}

/// When the cook really started and finished a step.
public struct StepProgress: Sendable, Hashable, Codable {
    public var stepID: UUID
    public var startedAt: Date?
    public var finishedAt: Date?
    /// Minutes the cook added to (or took off) the step's own time while it ran.
    public var adjustedMinutes: Int?

    public init(stepID: UUID, startedAt: Date?, finishedAt: Date?, adjustedMinutes: Int? = nil) {
        self.adjustedMinutes = adjustedMinutes
        self.stepID = stepID
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }
}

/// Servings chosen for one recipe in a cook session.
public struct RecipeServings: Sendable, Hashable, Codable {
    public var recipeID: UUID
    public var servings: Int

    public init(recipeID: UUID, servings: Int) {
        self.recipeID = recipeID
        self.servings = servings
    }
}
