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

    /// The next time the clock shows the picked hour and minute: today, or tomorrow
    /// if that has already gone by.
    /// `keeping`: a later day the cook already chose stays, whatever the time.
    static func serveDate(hourMinuteFrom picked: Date, now: Date, keeping chosen: Date? = nil, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: picked)
        if let chosen, chosen > now, !calendar.isDate(chosen, inSameDayAs: now),
           let kept = calendar.date(bySettingHour: parts.hour ?? 19, minute: parts.minute ?? 0, second: 0, of: chosen) { return kept }
        guard let today = calendar.date(bySettingHour: parts.hour ?? 19, minute: parts.minute ?? 0, second: 0, of: now) else { return picked }
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    /// First suggestion for "Eat at": 7 PM today, or the next quarter hour the dishes
    /// can make if 7 is too soon.
    static func suggestedServeTime(earliest: Date, calendar: Calendar = .current) -> Date {
        if let seven = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: earliest), seven >= earliest { return seven }
        return nextQuarterHour(earliest)
    }

    static func nextQuarterHour(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 900).rounded(.up) * 900)
    }

    /// An unused plan from an earlier day keeps its clock time but moves to the next one.
    func refreshServeTime(of session: CookSession, context: ModelContext, now: Date = Date()) {
        guard session.status == .planned, let target = session.targetServeAt,
              now.timeIntervalSince(target) > Tonight.cookingGrace else { return }
        setServeTime(Self.serveDate(hourMinuteFrom: target, now: now), for: session, context: context)
    }

    func setServeTime(_ date: Date?, for session: CookSession, context: ModelContext) {
        session.targetServeAt = date
        try? context.save()
    }

    // MARK: Do ahead

    /// The same time of day, on the first day that leaves time for the ahead steps.
    static func laterServeTime(for task: AheadTask, asked: Date?, now: Date, calendar: Calendar = .current) -> Date {
        let asked = asked ?? calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now) ?? now
        return calendar.date(byAdding: .day, value: task.daysNeeded(now: now), to: asked) ?? asked
    }

    func decideAhead(_ decision: AheadChoice.Decision, for task: AheadTask, in session: CookSession, context: ModelContext) {
        for id in task.stepIDs { session.decide(decision, for: id) }
        try? context.save()
    }

    func undecideAhead(for recipe: Recipe, in session: CookSession, context: ModelContext) {
        let ids = Set(recipe.aheadSteps.map(\.id))
        session.aheadChoices.removeAll { ids.contains($0.stepID) }
        try? context.save()
    }

    /// Saves the plan and marks the session as cooking (cooking mode picks it up).
    func startCooking(_ preview: TimelinePreview, session: CookSession, context: ModelContext) throws {
        session.plan = preview.plannedSteps
        session.status = .cooking
        try context.save()
    }
}
