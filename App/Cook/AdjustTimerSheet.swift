import CookFlowCore
import SwiftData
import SwiftUI

/// Change or end one timer while cooking. Figma: Sheet/AdjustTimer.
struct AdjustTimerSheet: View {
    let stepID: UUID
    let session: CookSession
    let model: CookingViewModel
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let now = timeline.date
            let snapshot = CookingSnapshot(session: session, now: now, originalServeAt: model.originalServeAt(session, context: context))
            let running = snapshot.running.first { $0.step.id == stepID }
            let step = running?.step ?? snapshot.current.flatMap { $0.id == stepID ? $0 : nil }
            let left = running.map { $0.endsAt.timeIntervalSince(now) } ?? (step == nil ? nil : model.remaining(snapshot, now: now))
            VStack(spacing: DesignTokens.Spacing.lg) {
                if let step, let left {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Text(step.dishEmoji).accessibilityHidden(true)
                        Text([step.equipmentLabel, step.dishTitle].compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .multilineTextAlignment(.center)
                    }
                    .tokenFont(.headline)
                    Text(left >= 0 ? "\(CookingViewModel.clock(left)) left" : "\(CookingViewModel.clock(-left)) over")
                        .tokenFont(.title2)
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        ForEach([-5, -1, 1, 5], id: \.self) { minutes in
                            let allowed = model.canAdjust(stepID, byMinutes: minutes, snapshot: snapshot, now: now)
                            Button { model.adjust(stepID, byMinutes: minutes, in: session, context: context) } label: {
                                Text(minutes < 0 ? "−\(-minutes)" : "+\(minutes)").fixedSize().frame(maxWidth: .infinity)
                            }
                            .buttonStyle(StickerButtonStyle(kind: .secondary))
                            .disabled(!allowed)
                            .opacity(allowed ? 1 : 0.4)
                            .accessibilityLabel(Self.changeLabel(minutes))
                        }
                    }
                    Text(outcome(snapshot, endsAt: now.addingTimeInterval(max(0, left))))
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .multilineTextAlignment(.center)
                    Button {
                        model.endNow(stepID, in: session, context: context)
                        dismiss()
                    } label: { Text("End now").frame(maxWidth: .infinity) }
                        .buttonStyle(StickerButtonStyle())
                } else {
                    Text("This timer has finished.")
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Button { dismiss() } label: { Text("Close").frame(maxWidth: .infinity) }
                        .buttonStyle(StickerButtonStyle())
                }
            }
            .padding(DesignTokens.Spacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .presentationDetents([.height(340), .large])
        .presentationDragIndicator(.visible)
    }

    /// "Add 5 minutes", "Take off 1 minute".
    private static func changeLabel(_ minutes: Int) -> String {
        let amount = CookingCommandRunner.count(abs(minutes))
        return minutes < 0 ? String(localized: "Take off \(amount)") : String(localized: "Add \(amount)")
    }

    /// "Done at 6:50 PM · dinner still at 7:00 PM".
    private func outcome(_ snapshot: CookingSnapshot, endsAt: Date) -> String {
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        let done = String(localized: "Done at \(time(endsAt))")
        guard let serveAt = snapshot.serveAt else { return done }
        return snapshot.minutesBehind >= 1
            ? String(localized: "\(done) · dinner now at \(time(serveAt))")
            : String(localized: "\(done) · dinner still at \(time(serveAt))")
    }
}

/// "Rice cooker ended" with Undo, for a few seconds.
struct UndoBanner: View {
    let label: String
    let onUndo: () -> Void

    var body: some View {
        HStack {
            Text("\(label) ended").tokenFont(.subheadline).foregroundStyle(DesignTokens.Color.textPrimary)
            Spacer()
            Button("Undo", action: onUndo)
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
    }
}
