import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import SwiftUI

/// What to do with a new dish while a meal is already cooking.
enum MidCookChoice: Equatable { case join, startNew }

/// Changes to a meal that is already cooking: stop it, or cook another dish with it.
@MainActor
enum MidCook {
    /// The meal on the stove right now, if there is one.
    static func session(in sessions: [CookSession], now: Date = Date()) -> CookSession? {
        CookingResume.session(in: sessions, now: now)
    }

    /// Stops every meal still cooking, except `kept`. They don't go in the diary.
    /// Returns the stopped meals' ids, to end what they show outside the app.
    @discardableResult
    static func stop(_ sessions: [CookSession], except kept: CookSession? = nil, context: ModelContext, pauseStore: CookingPauseStore = .standard) throws -> [UUID] {
        let cooking = sessions.filter { $0.status == .cooking && $0.id != kept?.id }
        for session in cooking {
            session.status = .abandoned
            pauseStore.save(CookingPause(pausedAt: nil, pausedSeconds: 0), for: session.id)
        }
        if !cooking.isEmpty { try context.save() }
        return cooking.map(\.id)
    }

    /// Cooks `recipe` along with the meal on the stove: what is done or running stays
    /// as it is, and the rest is planned again with the new dish's steps.
    static func join(_ recipe: Recipe, servings: Int, to session: CookSession, context: ModelContext,
                     replanner: CookingReplanner = CookingReplanner(), now: Date = Date()) throws {
        let kitchen = CookingReplanner.kitchen(in: context)
        // There is no time left for ahead steps: the quick way if there is one.
        // Otherwise the question said to add it only if they are done.
        let ahead = AheadPlan.undecided(in: [recipe], decisions: session.aheadDecisions, cookingStartsAt: now)
        // Says what is wrong (say, no oven) before the meal changes.
        _ = try TimelinePlanner.preview(recipes: [recipe], kitchen: kitchen, serveAt: nil, now: now)

        let before = (recipes: session.recipes, choices: session.aheadChoices, plan: session.plan)
        for task in ahead { for id in task.stepIDs { session.decide(task.quickMinutes == nil ? .done : .quick, for: id) } }
        session.recipes = (session.recipes ?? []) + [recipe]
        replanner.replan(session, kitchen: kitchen, now: now)
        let planned = Set(session.plan.map(\.stepID))
        guard recipe.schedulerSteps(ahead: session.aheadDecisions).allSatisfy({ planned.contains($0.id) }) else {
            (session.recipes, session.aheadChoices, session.plan) = before
            throw TimelineProblem(message: String(localized: "Couldn't fit \(recipe.title) into this meal."))
        }
        session.setServings(servings, for: recipe)
        // Dinner is later because the cook asked for more, not because they are behind.
        session.targetServeAt = session.plan.map(\.end).max()
        try context.save()
    }

    /// Whether a dish has work for hours before cooking and no quick way to do it.
    static func needsWorkAhead(_ steps: [StepDraft]) -> Bool {
        let ahead = steps.filter(\.isAhead)
        guard !ahead.isEmpty, ahead.count < steps.count else { return false }
        return !AheadPlan.canBeQuick(ahead)
    }
}

extension TimelineProblem: LocalizedError {
    var errorDescription: String? { message }
}

/// Asks before a new dish changes a meal that is cooking.
/// Figma: Screen/RecipeCheck (already cooking).
struct MidCookQuestion: ViewModifier {
    @Binding var isAsking: Bool
    let dish: String
    let needsWorkAhead: Bool
    let session: CookSession?
    let onChoose: (MidCookChoice) -> Void

    private var hasRoom: Bool { (session?.recipes ?? []).count < RecipeDetailViewModel.maxDishesTonight }

    func body(content: Content) -> some View {
        content.alert("You're already cooking", isPresented: $isAsking) {
            if hasRoom { Button("Add to this meal") { onChoose(.join) } }
            Button("Stop it and start new", role: .destructive) { onChoose(.startNew) }
            Button("Cancel", role: .cancel) {}
        } message: { Text(message) }
    }

    private var message: String {
        let cooking = PlanViewModel.dishes(of: session).map(\.title).formatted(.list(type: .and).locale(AppLanguage.current.locale))
        guard hasRoom else {
            return String(localized: "\(cooking): that's \(RecipeDetailViewModel.maxDishesTonight) dishes, the most for one meal. Stop it to start a new meal with \(dish)?")
        }
        let question = String(localized: "On the stove: \(cooking). Add \(dish) and CookFlow re-plans the steps, or stop and start a new meal.")
        guard needsWorkAhead else { return question }
        return question + "\n\n" + String(localized: "\(dish) needs work hours ahead. Add it only if that's done.")
    }
}

extension View {
    /// Figma: Screen/CookingMode (stop?).
    func stopCookingQuestion(_ isAsking: Binding<Bool>, onStop: @escaping () -> Void) -> some View {
        alert("Stop cooking?", isPresented: isAsking) {
            Button("Stop cooking", role: .destructive, action: onStop)
            Button("Keep cooking", role: .cancel) {}
        } message: {
            Text("Every timer ends. Your recipes stay saved, but this meal won't be in your diary.")
        }
    }
}

/// The meal on the stove, on the Cook tab: where it is, back to it, or stop it.
/// Figma: Screen/Cook (cooking now).
struct CookingNowCard: View {
    let snapshot: CookingSnapshot
    let onBack: () -> Void
    let onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            CookingStatusPill(snapshot: snapshot)
            if let step = snapshot.current ?? snapshot.running.first?.step {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    Text(step.dishEmoji).accessibilityHidden(true)
                    Text(step.dishTitle)
                }
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Text(headline)
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Step \(snapshot.progress.filter { $0 }.count) of \(snapshot.progress.count)")
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Button(action: onBack) { Text("Back to cooking").frame(maxWidth: .infinity) }
                .buttonStyle(StickerButtonStyle())
            Button(action: onStop) { Text("Stop cooking").frame(maxWidth: .infinity) }
                .buttonStyle(StickerButtonStyle(kind: .secondary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.lg)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
    }

    private var headline: String {
        if let current = snapshot.current { return current.text }
        if let next = snapshot.upNext.first { return next.text }
        return snapshot.isFinished ? String(localized: "Every step is done") : String(localized: "Nothing to do right now")
    }
}

/// "On time · serve 7:00" or "8 min behind · serve 7:08".
struct CookingStatusPill: View {
    let snapshot: CookingSnapshot

    var body: some View {
        let behind = snapshot.minutesBehind >= 2
        let color = behind ? DesignTokens.Color.statusWarning : DesignTokens.Color.statusSuccess
        Label(snapshot.statusText { $0.formatted(date: .omitted, time: .shortened) }, systemImage: behind ? "clock" : "checkmark")
            .labelStyle(CompactLabelStyle())
            .tokenFont(.footnote)
            .foregroundStyle(color)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.xs + 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}
