import CookFlowCore
import Foundation
import Observation
import SwiftData

/// Tonight's dishes: which recipes, how many servings, and when to serve.
@MainActor
@Observable
final class PlanViewModel {
    static let maxDishes = RecipeDetailViewModel.maxDishesTonight

    /// Tonight's meal (see `Tonight`).
    static func tonight(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        Tonight.session(in: sessions, now: now)
    }

    /// Dishes in a stable order (CloudKit doesn't keep relationship order).
    static func dishes(of session: CookSession?) -> [Recipe] {
        (session?.recipes ?? []).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    // MARK: Picking dishes

    var picked: Set<UUID> = []

    func beginPicking(from session: CookSession?) {
        picked = Set(Self.dishes(of: session).map(\.id))
    }

    func canPick(_ recipe: Recipe) -> Bool {
        picked.contains(recipe.id) || picked.count < Self.maxDishes
    }

    func togglePick(_ recipe: Recipe) {
        if picked.contains(recipe.id) {
            picked.remove(recipe.id)
        } else if picked.count < Self.maxDishes {
            picked.insert(recipe.id)
        }
    }

    /// Makes tonight's dishes match `picked`, creating the plan if needed. New dishes
    /// start at their own servings.
    func applyPicks(from recipes: [Recipe], sessions: [CookSession], context: ModelContext, now: Date = Date()) throws {
        let session = Tonight.editablePlan(in: sessions, now: now) ?? {
            let s = CookSession(targetServeAt: nil, createdAt: now)
            context.insert(s)
            return s
        }()
        let chosen = recipes.filter { picked.contains($0.id) }
        session.recipes = chosen
        session.servingsByRecipe.removeAll { entry in !picked.contains(entry.recipeID) }
        try context.save()
    }

    // MARK: Editing a dish

    func changeServings(of recipe: Recipe, by delta: Int, in session: CookSession, context: ModelContext) {
        let next = RecipeDetailViewModel.servingsRange.clamped(session.servings(for: recipe) + delta)
        session.setServings(next, for: recipe)
        try? context.save()
    }

    func remove(_ recipe: Recipe, from session: CookSession, context: ModelContext) {
        session.recipes = (session.recipes ?? []).filter { $0.id != recipe.id }
        session.servingsByRecipe.removeAll { $0.recipeID == recipe.id }
        try? context.save()
    }

    // MARK: Serve time

    /// Today at the picked hour and minute; nil means "start now".
    static func serveDate(hourMinuteFrom picked: Date, now: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: picked)
        return calendar.date(bySettingHour: parts.hour ?? 19, minute: parts.minute ?? 0, second: 0, of: now) ?? picked
    }

    func setServeTime(_ date: Date?, for session: CookSession, context: ModelContext) {
        session.targetServeAt = date
        try? context.save()
    }

    /// Saves the plan and marks the session as cooking (cooking mode picks it up).
    func startCooking(_ preview: TimelinePreview, session: CookSession, context: ModelContext) throws {
        session.plan = preview.plannedSteps
        session.status = .cooking
        try context.save()
    }
}
