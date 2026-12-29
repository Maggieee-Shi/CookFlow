import CookFlowCore
import Foundation

/// What one of tonight's dishes needs hours before cooking, like drying a steak
/// overnight in the fridge.
struct AheadTask: Identifiable, Equatable {
    /// The recipe's id.
    let id: UUID
    let dish: String
    var emoji = ""
    let stepIDs: [UUID]
    let texts: [String]
    let minutes: Int
    /// How long the quick version takes on the day; nil if there is none.
    let quickMinutes: Int?
    let startBy: Date

    func isLate(now: Date) -> Bool { startBy < now }

    /// Whole days to move the meal so there is time, at the same time of day.
    func daysNeeded(now: Date) -> Int {
        max(Int((now.timeIntervalSince(startBy) / 86_400).rounded(.up)), 1)
    }
}

@MainActor
enum AheadPlan {
    /// Longer than this can't move to the day itself without a quick version.
    private static let longWait = 60

    /// Dishes with ahead steps the cook hasn't decided about. `cookingStartsAt` is when
    /// the first step on the day starts.
    static func undecided(in dishes: [Recipe], decisions: [UUID: AheadChoice.Decision], cookingStartsAt start: Date) -> [AheadTask] {
        dishes.compactMap { recipe in
            let steps = recipe.aheadSteps
            guard !steps.isEmpty, steps.contains(where: { decisions[$0.id] == nil }) else { return nil }
            let minutes = steps.map(\.durationMin).reduce(0, +)
            return AheadTask(
                id: recipe.id, dish: recipe.title, emoji: recipe.emoji, stepIDs: steps.map(\.id), texts: steps.map(\.text), minutes: minutes,
                quickMinutes: canBeQuick(steps.map { StepDraft($0) }) ? steps.map { $0.quickText.isEmpty ? $0.durationMin : $0.quickMinutes }.reduce(0, +) : nil,
                startBy: start.addingTimeInterval(TimeInterval(-minutes * 60))
            )
        }
        .sorted { $0.startBy < $1.startBy }
    }

    /// Whether these ahead steps can all be done on the day instead.
    static func canBeQuick(_ steps: [StepDraft]) -> Bool {
        steps.allSatisfy { !$0.quickText.isEmpty || $0.durationMin < longWait } && steps.contains { !$0.quickText.isEmpty }
    }

    /// Dishes whose ahead steps are decided, to show and to change.
    static func decided(in dishes: [Recipe], decisions: [UUID: AheadChoice.Decision]) -> [(recipe: Recipe, decision: AheadChoice.Decision)] {
        dishes.compactMap { recipe in
            let steps = recipe.aheadSteps
            guard let first = steps.first, steps.allSatisfy({ decisions[$0.id] != nil }) else { return nil }
            return decisions[first.id].map { (recipe, $0) }
        }
    }

    /// The next thing to start before cooking, if there is still time for it.
    static func next(for session: CookSession, cookingStartsAt start: Date, now: Date) -> AheadTask? {
        undecided(in: PlanViewModel.dishes(of: session), decisions: session.aheadDecisions, cookingStartsAt: start).first { !$0.isLate(now: now) }
    }
}
