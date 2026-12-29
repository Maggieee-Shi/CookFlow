import CookFlowCore
import Foundation
import NaturalLanguage
import Scheduler

/// Tonight's plan, laid out for the timeline chart.
struct TimelinePreview: Equatable {
    struct Bar: Identifiable, Equatable {
        let id: UUID
        let label: String
        let start: Date
        let end: Date
        /// The hands-on part runs from `start` to here.
        let handsOnEnd: Date
    }

    struct Lane: Identifiable, Equatable {
        let id: UUID
        let emoji: String
        let title: String
        let bars: [Bar]
    }

    let lanes: [Lane]
    let startAt: Date
    let serveAt: Date
    let handsOnMinutes: Int
    /// The serve time asked for; nil for "start now".
    let requestedServeAt: Date?
    let plannedSteps: [PlannedStep]

    /// The plan had to move later than asked because it would have started in the past.
    var isLaterThanAsked: Bool {
        guard let requestedServeAt else { return false }
        return serveAt.timeIntervalSince(requestedServeAt) >= 60
    }

    var minutesLate: Int {
        guard let requestedServeAt else { return 0 }
        return max(Int((serveAt.timeIntervalSince(requestedServeAt) / 60).rounded()), 0)
    }

    /// There is time before the first step (false for ASAP, or when it starts this minute).
    func startsLater(than now: Date) -> Bool { startAt.timeIntervalSince(now) >= 60 }

    /// Axis from the quarter hour before the start to the quarter hour after serving.
    var axis: (start: Date, end: Date, ticks: [Date]) {
        let span = serveAt.timeIntervalSince(startAt) / 60
        let step: Double = span <= 120 ? 15 : span <= 240 ? 30 : 60
        let start = Self.floor(startAt, minutes: step)
        let end = Swift.max(Self.ceil(serveAt, minutes: step), start.addingTimeInterval(step * 60))
        let ticks = stride(from: start.timeIntervalSinceReferenceDate, through: end.timeIntervalSinceReferenceDate, by: step * 60)
            .map(Date.init(timeIntervalSinceReferenceDate:))
        return (start, end, ticks)
    }

    private static func floor(_ date: Date, minutes: Double) -> Date {
        let seconds = minutes * 60
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / seconds).rounded(.down) * seconds)
    }

    private static func ceil(_ date: Date, minutes: Double) -> Date {
        let seconds = minutes * 60
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / seconds).rounded(.up) * seconds)
    }
}

/// Why tonight can't be planned, worded for the screen.
struct TimelineProblem: Error, Equatable {
    let message: String
}

enum TimelinePlanner {
    /// Plans `recipes` together in `kitchen`, served at `serveAt` (or starting `now`).
    @MainActor
    static func preview(
        recipes: [Recipe], kitchen: Kitchen, serveAt: Date?, now: Date, ahead: [UUID: AheadChoice.Decision] = [:], scheduler: any Scheduling = CookScheduler()
    ) throws(TimelineProblem) -> TimelinePreview {
        let steps = recipes.flatMap { $0.schedulerSteps(ahead: ahead) }
        let plan: Plan
        do {
            plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)
        } catch let error as SchedulerError {
            throw problem(for: error, recipes: recipes)
        } catch {
            throw TimelineProblem(message: String(localized: "Couldn't plan tonight: \(error.localizedDescription)"))
        }
        return TimelinePreview(
            lanes: lanes(recipes, steps: steps, plan: plan), startAt: plan.startAt, serveAt: plan.serveAt,
            handsOnMinutes: steps.map(\.activeMin).reduce(0, +),
            requestedServeAt: serveAt,
            plannedSteps: plan.steps.map { PlannedStep(stepID: $0.stepID, start: $0.start, end: $0.end, equipmentUnit: $0.equipmentUnit) }
        )
    }

    /// The timeline of a meal that is cooking, as it really goes. Nil without a plan.
    @MainActor
    static func cooking(_ session: CookSession) -> TimelinePreview? {
        guard let plan = CookingReplanner.plan(from: session.plan) else { return nil }
        let dishes = PlanViewModel.dishes(of: session)
        let steps = dishes.flatMap { $0.schedulerSteps(adjusted: session.adjustedMinutes, ahead: session.aheadDecisions) }
        return TimelinePreview(
            lanes: lanes(dishes, steps: steps, plan: plan), startAt: plan.startAt, serveAt: plan.serveAt,
            handsOnMinutes: steps.map(\.activeMin).reduce(0, +), requestedServeAt: session.targetServeAt, plannedSteps: session.plan
        )
    }

    @MainActor
    private static func lanes(_ recipes: [Recipe], steps: [SchedulerStep], plan: Plan) -> [TimelinePreview.Lane] {
        let hands = Dictionary(steps.map { ($0.id, $0.activeMin) }, uniquingKeysWith: { first, _ in first })
        let placed = Dictionary(plan.steps.map { ($0.stepID, $0) }, uniquingKeysWith: { first, _ in first })
        return recipes.map { recipe in
            TimelinePreview.Lane(
                id: recipe.id, emoji: recipe.emoji, title: recipe.title,
                bars: recipe.orderedSteps.compactMap { step in
                    guard let p = placed[step.id] else { return nil }
                    return TimelinePreview.Bar(
                        id: step.id, label: shortLabel(step.text), start: p.start, end: p.end,
                        handsOnEnd: min(p.end, p.start.addingTimeInterval(TimeInterval((hands[step.id] ?? 0) * 60)))
                    )
                }
                .sorted { $0.start < $1.start }
            )
        }
    }

    /// The first word of the step, for the bar: "Sear", "Simmer".
    static func shortLabel(_ text: String) -> String {
        // Finds words in Chinese and Japanese too, which don't put spaces between them.
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        let range = tokenizer.tokens(for: text.startIndex..<text.endIndex).first
        let trimmed = range.map { String(text[$0]) } ?? ""
        return trimmed.prefix(1).uppercased() + trimmed.dropFirst()
    }

    @MainActor
    private static func problem(for error: SchedulerError, recipes: [Recipe]) -> TimelineProblem {
        let id = error.stepIDs.first
        let owner = recipes.first { r in r.orderedSteps.contains { $0.id == id } }
        let number = owner.flatMap { r in r.orderedSteps.firstIndex { $0.id == id } }.map { $0 + 1 }
        let place = switch (owner, number) {
        case (let owner?, let number?): String(localized: "“\(owner.title)”, step \(number)")
        case (let owner?, nil): "“\(owner.title)”"
        default: String(localized: "A recipe")
        }
        switch error {
        case .impossibleEquipment(_, let kind):
            return TimelineProblem(message: String(localized: "\(place) needs a \(kind.displayName), and your kitchen has none. Add one in Kitchen."))
        case .cycle:
            return TimelineProblem(message: String(localized: "\(place) has steps that wait on each other. Fix it in the recipe editor."))
        case .invalidDuration:
            return TimelineProblem(message: String(localized: "\(place) has a timing problem. Fix it in the recipe editor."))
        case .duplicateStep, .missingDependency:
            return TimelineProblem(message: String(localized: "\(place) has a step that depends on another recipe. Fix it in the recipe editor."))
        }
    }
}
