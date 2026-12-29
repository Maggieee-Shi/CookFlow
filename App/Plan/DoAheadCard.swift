import CookFlowCore
import SwiftData
import SwiftUI

/// "Start ahead: crying tiger steak". Says what to do and by when, or that it's too
/// late and what the choices are. Figma: Screen/Cook (tonight, do ahead).
struct DoAheadCard: View {
    let task: AheadTask
    let session: CookSession
    let now: Date
    let model: PlanViewModel
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
                IngredientSticker(emoji: task.emoji).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("Start ahead: \(task.dish)")
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(task.texts.enumerated()), id: \.offset) { _, text in
                        Text(text).tokenFont(.subheadline).foregroundStyle(DesignTokens.Color.textPrimary)
                    }
                }
            }
            Text(timing).tokenFont(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
            if let quick = task.quickMinutes {
                choice(String(localized: "Use the quick version, \(StepMeta.duration(quick))"), prominent: isLate) {
                    model.decideAhead(.quick, for: task, in: session, context: context)
                }
            }
            if isLate {
                let day = laterDay
                choice(day.isTomorrow ? String(localized: "Cook it tomorrow instead") : String(localized: "Cook it on \(day.date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.current.locale))) instead"),
                       prominent: task.quickMinutes == nil) {
                    model.setServeTime(day.date, for: session, context: context)
                }
            }
            Button("I already did this") { model.decideAhead(.done, for: task, in: session, context: context) }
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.accentSoft)
    }

    private var isLate: Bool { session.targetServeAt == nil || task.isLate(now: now) }

    private var timing: String {
        let length = StepMeta.duration(task.minutes)
        guard let target = session.targetServeAt else { return String(localized: "Needs \(length) before you can cook.") }
        if isLate { return String(localized: "Needs \(length), so not in time for \(DayTime.text(target, now: now)).") }
        return String(localized: "Needs \(length). Start by \(DayTime.text(task.startBy, now: now)).")
    }

    private var laterDay: (date: Date, isTomorrow: Bool) {
        let date = PlanViewModel.laterServeTime(for: task, asked: session.targetServeAt, now: now)
        return (date, Calendar.current.isDateInTomorrow(date))
    }

    private func choice(_ title: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }.buttonStyle(StickerButtonStyle(kind: prominent ? .primary : .secondary))
    }
}

/// "Crying tiger steak: done ahead" with a way back after a wrong tap.
struct AheadDecidedRow: View {
    let recipe: Recipe
    let decision: AheadChoice.Decision
    let session: CookSession
    let model: PlanViewModel
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(decision == .done ? "\(recipe.title): done ahead" : "\(recipe.title): quick version")
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Spacer(minLength: DesignTokens.Spacing.sm)
            Button("Change") { model.undecideAhead(for: recipe, in: session, context: context) }
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(minHeight: 44)
                .accessibilityLabel("Change what you did ahead for \(recipe.title)")
        }
    }
}

/// "7:00 PM" today, "Saturday 7:00 PM" on another day.
enum DayTime {
    static func text(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.wide).hour().minute().locale(AppLanguage.current.locale))
    }
}
