import ActivityKit
import SwiftUI
import WidgetKit

/// The cooking Live Activity: current step and its timer, the next step, and anything
/// running hands-off. Figma: Screen/LiveActivity (lock screen), Screen/LiveActivity (Dynamic Island).
struct CookingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CookingActivityAttributes.self) { context in
            LockScreenCookingView(state: context.state)
                .environment(\.locale, context.attributes.locale)
                .activityBackgroundTint(DesignTokens.Color.bgSurface)
                .activitySystemActionForegroundColor(DesignTokens.Color.textPrimary)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: DesignTokens.Spacing.xs + 2) {
                        Text(state.dishEmoji)
                        Text(state.equipment ?? state.dishTitle)
                            .tokenFont(.footnote)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.leading, DesignTokens.Spacing.xs)
                    .environment(\.locale, context.attributes.locale)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StepTimerText(state: state)
                        .tokenFont(.title2)
                        .foregroundStyle(DesignTokens.Color.accentPrimary)
                        .padding(.trailing, DesignTokens.Spacing.xs)
                        .environment(\.locale, context.attributes.locale)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text(state.step)
                            .tokenFont(.headline)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let next = state.next {
                            NextLine(next: next, showsEmoji: false)
                        }
                    }
                    .padding(.horizontal, DesignTokens.Spacing.xs)
                    .environment(\.locale, context.attributes.locale)
                }
            } compactLeading: {
                Text(state.dishEmoji)
                    .accessibilityLabel(state.dishTitle)
            } compactTrailing: {
                StepTimerText(state: state)
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    // A timer text sizes itself for "0:00:00"; give it room for "12:52".
                    .frame(width: 60, alignment: .trailing)
                    .environment(\.locale, context.attributes.locale)
            } minimal: {
                Text(state.dishEmoji)
                    .accessibilityLabel(state.dishTitle)
            }
            .keylineTint(DesignTokens.Color.accentPrimary)
        }
    }
}

/// Lock screen banner.
struct LockScreenCookingView: View {
    @Environment(\.locale) private var locale
    let state: CookingActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(alignment: .center, spacing: DesignTokens.Spacing.md) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    HStack(spacing: DesignTokens.Spacing.xs + 2) {
                        Text(state.dishEmoji)
                        Text(state.dishLine)
                            .tokenFont(.footnote)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                            .lineLimit(1)
                    }
                    Text(state.step)
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                StepTimerText(state: state)
                    .tokenFont(.title2)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(maxWidth: 96, alignment: .trailing)
            }
            if state.isPaused {
                Text("PAUSED")
                    .tokenFont(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            } else {
                ProgressView(timerInterval: state.timerStart...max(state.timerStart, state.timerEnd), countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(DesignTokens.Color.accentPrimary)
                .accessibilityHidden(true)
            }
            if let next = state.next {
                NextLine(next: next, showsEmoji: true)
            }
            if let running = state.running {
                HStack(spacing: DesignTokens.Spacing.xs + 2) {
                    Text(running.dishEmoji)
                    Text(running.dishTitle)
                    Text("·")
                    Text(timerInterval: Date.now...max(Date.now, running.endsAt), countsDown: true)
                        .monospacedDigit()
                    Text("left")
                }
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.dish1)
                .lineLimit(1)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(running.dishTitle) running, done at \(running.endsAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)))")
            }
        }
        .padding(DesignTokens.Spacing.lg)
    }
}

/// The step timer: counts down on its own, stops at 0:00; frozen while paused.
struct StepTimerText: View {
    @Environment(\.locale) private var locale
    let state: CookingActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.isPaused {
                Text(state.pausedClock)
            } else {
                Text(timerInterval: state.timerStart...max(state.timerStart, state.timerEnd), countsDown: true)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .accessibilityLabel(state.isPaused ? "Timer paused at \(state.pausedClock)" : "Step timer, ends at \(state.timerEnd.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)))")
    }
}

/// "NEXT 6:15 🐷 Simmer the pork".
struct NextLine: View {
    @Environment(\.locale) private var locale
    let next: CookingActivityAttributes.ContentState.Next
    let showsEmoji: Bool

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text("NEXT")
                .tokenFont(.caption)
                .foregroundStyle(DesignTokens.Color.textTertiary)
            Text(next.start, format: .dateTime.hour().minute())
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            if showsEmoji { Text(next.dishEmoji) }
            Text(next.text)
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Next at \(next.start.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))): \(next.text)")
    }
}

#if DEBUG
private extension CookingActivityAttributes.ContentState {
    static let sample = Self(
        step: "Sear the pork and melt the sugar until amber.", dishTitle: "Red-braised pork belly", dishEmoji: "🐷",
        equipment: "Burner 1", timerStart: .now, timerEnd: .now.addingTimeInterval(402), pausedRemaining: nil,
        next: .init(text: "Simmer the pork", dishEmoji: "🐷", start: .now.addingTimeInterval(420)),
        running: .init(dishTitle: "Steamed rice", dishEmoji: "🍚", endsAt: .now.addingTimeInterval(1860))
    )
}

#Preview("Lock screen", as: .content, using: CookingActivityAttributes(sessionID: UUID())) {
    CookingLiveActivity()
} contentStates: {
    CookingActivityAttributes.ContentState.sample
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: CookingActivityAttributes(sessionID: UUID())) {
    CookingLiveActivity()
} contentStates: {
    CookingActivityAttributes.ContentState.sample
}
#endif
