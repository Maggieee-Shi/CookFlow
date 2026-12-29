import CookFlowCore
import SwiftData
import SwiftUI

/// One step at a time, the next two queued, anything simmering in the background.
/// Figma: Screen/CookingMode, Screen/CookingMode (Dark).
struct CookingModeView: View {
    let session: CookSession
    @State private var model = CookingViewModel()
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cookingAlerts) private var cookingAlerts
    /// Minutes late at the last step; set once dinner is served, which shows CookDoneView.
    @State private var servedMinutesLate: Int?
    @State private var adjusting: AdjustedTimer?
    @State private var handsFree = HandsFreeModel.forApp()
    @Environment(\.scenePhase) private var scenePhase

    private struct AdjustedTimer: Identifiable { let id: UUID }

    var body: some View {
        if let servedMinutesLate {
            CookDoneView(session: session, minutesLate: servedMinutesLate) { dismiss() }
        } else {
            cooking
        }
    }

    private var cooking: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let now = timeline.date
            let snapshot = CookingSnapshot(session: session, now: now, originalServeAt: model.originalServeAt(session, context: context))
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    topBar(snapshot)
                    ProgressSegments(progress: snapshot.progress)
                    if let undo = model.undo {
                        UndoBanner(label: undo.label) { model.undoEnd(in: session, context: context) }
                            .task(id: undo) {
                                try? await Task.sleep(for: .seconds(8))
                                if !Task.isCancelled { model.dismissUndo() }
                            }
                    }
                    if let current = snapshot.current {
                        CurrentStepCard(step: current, number: (snapshot.steps.firstIndex(of: current) ?? 0) + 1, total: snapshot.steps.count)
                        HandsFreeCard(model: handsFree)
                        if let remaining = model.remaining(snapshot, now: now) {
                            VStack(spacing: DesignTokens.Spacing.xs) {
                                TimerRing(remaining: remaining, total: TimeInterval(current.durationMin * 60))
                                Button("Change time") { adjusting = AdjustedTimer(id: current.id) }
                                    .tokenFont(.headline)
                                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                                    .frame(minHeight: 44)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        controls
                    } else if !snapshot.running.isEmpty {
                        WaitingCard(running: snapshot.running)
                        HandsFreeCard(model: handsFree)
                    }
                    ForEach(snapshot.running, id: \.step.id) { running in
                        Button { adjusting = AdjustedTimer(id: running.step.id) } label: { RunningCard(running: running, now: now) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Change or end this timer")
                    }
                    if !snapshot.upNext.isEmpty { UpNextList(steps: snapshot.upNext) }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.sm)
            }
            .onChange(of: snapshot.isFinished, initial: true) { _, finished in
                if finished {
                    model.finishIfDone(session, now: now)
                    try? context.save()
                    model.syncOutside(session, now: now)
                    // Late compared with when the meal really finished, not when this opened.
                    let finishedAt = min(now, snapshot.serveAt ?? now)
                    let original = model.originalServeAt(session, context: context) ?? finishedAt
                    withAnimation(reduceMotion ? nil : .snappy) {
                        servedMinutesLate = Int(finishedAt.timeIntervalSince(original) / 60)
                    }
                }
            }
            .onChange(of: snapshot.running.map(\.step.id)) { old, new in
                // Said only for timers that ran out, not ones the cook just ended.
                for id in old where !new.contains(id) && model.undo == nil {
                    if let step = snapshot.steps.first(where: { $0.id == id }) {
                        handsFree.say(CookingCommandRunner.finished(step))
                    }
                }
                // A hands-off step finished in the background: refresh the Live Activity.
                model.syncOutside(session, now: now)
            }
            .onChange(of: snapshot.current?.id) { _, _ in
                model.clearPause(session)
                model.syncOutside(session, now: now)
                if let step = snapshot.current {
                    if handsFree.isOn {
                        handsFree.say(CookingCommandRunner.describeNext(step))
                    } else {
                        AccessibilityNotification.Announcement(String(localized: "Next: \(step.dishTitle). \(step.text)")).post()
                    }
                }
            }
            .onChange(of: (model.remaining(snapshot, now: now) ?? 1) <= 0) { _, isUp in
                if isUp { handsFree.say(CookingCommandRunner.timeIsUp) }
            }
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .sheet(item: $adjusting) { AdjustTimerSheet(stepID: $0.id, session: session, model: model) }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.alerts = cookingAlerts
            model.restore(session)
            model.begin(session, context: context)
            model.refresh(session, context: context)
            model.syncOutside(session)
            handsFree.onCommand = { command in
                let reply = CookingCommandRunner.run(command, session: session, model: model, context: context)
                // A new step is read out when it appears on screen.
                let hasNewStep = command == .done && CookingSnapshot(session: session, now: Date()).current != nil
                return hasNewStep ? nil : reply
            }
            if handsFree.wasOn { startHandsFree() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { handsFree.suspend() }
            if phase == .active, handsFree.wasOn { startHandsFree() }
        }
        .onChange(of: handsFree.state) { old, new in
            // Only once the microphone is ready: switching it on would cut speech off.
            if old == .starting, new != .off, let current = CookingSnapshot(session: session, now: Date()).current {
                handsFree.say(CookingCommandRunner.describe(current))
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            handsFree.suspend()
        }
    }

    private func startHandsFree() {
        Task { await handsFree.turnOn() }
    }

    private func topBar(_ snapshot: CookingSnapshot) -> some View {
        HStack {
            Button { dismiss() } label: {
                Label("Timeline", systemImage: "chevron.left")
                    .labelStyle(CompactLabelStyle())
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
            }
            .accessibilityLabel("Back to timeline")
            Spacer()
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

    private var controls: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Button(model.isPaused ? "Resume" : "Pause") { model.togglePause(session) }
                .buttonStyle(StickerButtonStyle(kind: .secondary))
                .accessibilityHint(model.isPaused ? "Restarts the step timer" : "Stops the step timer")
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { model.next(session, context: context) }
            } label: {
                Text("Done, next step").frame(maxWidth: .infinity)
            }
            .buttonStyle(StickerButtonStyle())
        }
    }
}

/// One bar per step; filled once the step has started.
private struct ProgressSegments: View {
    let progress: [Bool]

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            ForEach(Array(progress.enumerated()), id: \.offset) { _, started in
                Capsule()
                    .fill(started ? DesignTokens.Color.accentPrimary : DesignTokens.Color.borderDefault)
                    .frame(height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(progress.filter { $0 }.count) of \(progress.count)")
    }
}

private struct CurrentStepCard: View {
    let step: CookingStep
    let number: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text(step.dishEmoji)
                Text(step.dishTitle)
            }
            .tokenFont(.subheadline)
            .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(step.text)
                .tokenFont(.stepDisplay)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            StepReasons(doneWhen: step.doneWhen, why: step.why)
            if let equipment = step.equipmentLabel {
                Label(equipment, systemImage: "flame")
                    .labelStyle(CompactLabelStyle())
                    .tokenFont(.footnote)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .padding(.vertical, DesignTokens.Spacing.xs + 2)
                    .background(DesignTokens.Color.bgSurfaceSecondary, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.xl)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(number) of \(total), \(step.dishTitle). \(step.text)\(step.equipmentLabel.map { ". \($0)" } ?? "")\(step.doneWhen.isEmpty ? "" : ". " + String(localized: "Done when: \(step.doneWhen)"))\(step.why.isEmpty ? "" : ". " + String(localized: "Why: \(step.why)"))")
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TimerRing: View {
    let remaining: TimeInterval
    let total: TimeInterval

    var body: some View {
        let fraction = total > 0 ? max(0, min(1, remaining / total)) : 0
        ZStack {
            Circle().stroke(DesignTokens.Color.borderDefault, lineWidth: 12)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(remaining < 0 ? DesignTokens.Color.statusWarning : DesignTokens.Color.accentPrimary,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(CookingViewModel.clock(remaining))
                .tokenFont(.timer)
                .monospacedDigit()
                .foregroundStyle(remaining < 0 ? DesignTokens.Color.statusWarning : DesignTokens.Color.textPrimary)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(DesignTokens.Spacing.xl)
        }
        .frame(width: 190, height: 190)
        .accessibilityElement()
        .accessibilityLabel(remaining >= 0
            ? "\(Int(remaining) / 60) minutes \(Int(remaining) % 60) seconds left"
            : "\(Int(-remaining) / 60) minutes over")
    }
}

/// A step finishing by itself: "Rice cooker · Steamed rice  31 min left".
private struct RunningCard: View {
    let running: CookingSnapshot.Running
    let now: Date

    var body: some View {
        let step = running.step
        let left = max(0, running.endsAt.timeIntervalSince(now))
        let total = running.total
        let title = [step.equipmentLabel, step.dishTitle].compactMap { $0 }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text(step.dishEmoji)
                Text(title).foregroundStyle(DesignTokens.Color.textPrimary).lineLimit(1)
                Spacer()
                Text(left >= 60 ? "\(Int((left / 60).rounded(.up))) min left" : "under a minute")
                    .foregroundStyle(DesignTokens.Color.statusWarning)
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            .tokenFont(.subheadline)
            ProgressView(value: 1 - min(1, left / total))
                .tint(DesignTokens.Color.statusWarning)
        }
        .padding(DesignTokens.Spacing.lg)
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DishTint.forEmoji(step.dishEmoji).softColor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(Int((left / 60).rounded(.up))) minutes left")
    }
}

/// Shown when the cook has nothing to do but wait.
private struct WaitingCard: View {
    let running: [CookingSnapshot.Running]

    var body: some View {
        let last = running.max { $0.endsAt < $1.endsAt }
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("Nothing to do right now")
                .tokenFont(.stepDisplay)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            if let last {
                Text("Waiting for \(last.step.dishTitle). Next step at \(last.endsAt.formatted(date: .omitted, time: .shortened)).")
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.xl)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
        .accessibilityElement(children: .combine)
    }
}

private struct UpNextList: View {
    let steps: [CookingStep]

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("UP NEXT")
                .tokenFont(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(steps) { step in
                HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.md) {
                    Text(step.plannedStart.formatted(date: .omitted, time: .shortened))
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text(step.dishEmoji)
                    Text(step.text)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    Text(step.isHandsOff ? "hands-off \(step.durationMin) min" : "\(step.durationMin) min")
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("At \(step.plannedStart.formatted(date: .omitted, time: .shortened)), \(step.dishTitle): \(step.text). \(step.durationMin) minutes\(step.isHandsOff ? String(localized: ", mostly hands-off") : "")")
            }
        }
    }
}

#if DEBUG
#Preview("Cooking") {
    let container = PreviewStore.sample()
    let session = PreviewStore.cookingSession(in: container)
    return CookingModeView(session: session).modelContainer(container)
}
#endif
