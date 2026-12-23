import CookFlowCore
import SwiftData
import SwiftUI

/// ASAP, or eat at a time with an optional reminder to start.
/// Figma: "When to eat" on Screen/Timeline (eat at) and Screen/Timeline (ASAP).
struct WhenToEatCard: View {
    let session: CookSession
    let preview: TimelinePreview
    let now: Date
    let model: PlanViewModel
    @Environment(\.modelContext) private var context
    @Environment(\.startReminders) private var reminders
    @State private var isSavingReminder = false
    @State private var reminderProblem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text("When do you want to eat?")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            SegmentedPill(options: [(true, String(localized: "ASAP")), (false, String(localized: "Eat at"))], selection: asap)
            if session.targetServeAt == nil {
                HStack {
                    Text("Ready about").tokenFont(.body).foregroundStyle(DesignTokens.Color.textSecondary)
                    Spacer()
                    Text(time(preview.serveAt)).tokenFont(.title2).foregroundStyle(DesignTokens.Color.textPrimary)
                }
                .accessibilityElement(children: .combine)
            } else {
                DatePicker(selection: serveTime, displayedComponents: .hourAndMinute) {
                    Text(isTomorrow ? "Dinner time, tomorrow" : "Dinner time")
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                .tint(DesignTokens.Color.accentPrimary)
                if preview.isLaterThanAsked { tooSoon }
                if preview.startsLater(than: now) {
                    Divider().overlay(DesignTokens.Color.borderDefault)
                    reminderToggle
                }
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
    }

    private var tooSoon: some View {
        let earliest = PlanViewModel.nextQuarterHour(preview.serveAt)
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Too soon. The earliest is \(time(preview.serveAt)), if you start now.")
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
            Button("Eat at \(time(earliest)) instead") { model.setServeTime(earliest, for: session, context: context) }
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(minHeight: 44)
        }
    }

    private var reminderToggle: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Toggle(isOn: reminderOn) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Remind me to start").tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                    Text(reminderDetail).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }
            .tint(DesignTokens.Color.accentHighlight)
            .disabled(isSavingReminder)
            if let reminderProblem { InlineError(message: reminderProblem) }
        }
    }

    private var reminderDetail: String {
        StartReminders.isNotification(session.startReminderID)
            ? String(localized: "\(time(preview.startAt)), as a notification")
            : String(localized: "\(time(preview.startAt)), in Reminders")
    }

    // MARK: Choices

    private var asap: Binding<Bool> {
        Binding { session.targetServeAt == nil } set: { on in
            guard on != (session.targetServeAt == nil) else { return }
            // While ASAP is on, the preview's serve time is the earliest possible.
            model.setServeTime(on ? nil : PlanViewModel.suggestedServeTime(earliest: preview.serveAt), for: session, context: context)
        }
    }

    private var serveTime: Binding<Date> {
        Binding { session.targetServeAt ?? preview.serveAt } set: {
            model.setServeTime(PlanViewModel.serveDate(hourMinuteFrom: $0, now: Date()), for: session, context: context)
        }
    }

    private var reminderOn: Binding<Bool> {
        Binding { session.startReminderID != nil } set: { on in
            isSavingReminder = true
            reminderProblem = nil
            Task {
                do {
                    if on {
                        try await reminders.turnOn(for: session, startAt: preview.startAt, serveAt: preview.serveAt, context: context)
                    } else {
                        try await reminders.turnOff(for: session, context: context)
                    }
                } catch {
                    reminderProblem = (error as? LocalizedError)?.errorDescription ?? String(localized: "Couldn't change the reminder. Try again.")
                }
                isSavingReminder = false
            }
        }
    }

    private var isTomorrow: Bool { session.targetServeAt.map { !Calendar.current.isDate($0, inSameDayAs: now) } ?? false }
    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
