import CookFlowCore
import SwiftData
import SwiftUI

/// The Cook tab before cooking: when to serve, and every dish's steps on one
/// timeline. Figma: Screen/Timeline (eat at), Screen/Timeline (ASAP). (Named to avoid clashing with SwiftUI's TimelineView.)
struct TonightTimelineView: View {
    @Query private var sessions: [CookSession]
    @Query(sort: \Recipe.title) private var recipes: [Recipe]
    @Query private var equipment: [Equipment]
    @Environment(\.modelContext) private var context
    @State private var model = PlanViewModel()
    @State private var isPicking = false
    @State private var isEditingKitchen = false
    @State private var now = Date()
    @State private var cookingSession: CookSession?

    var body: some View {
        let session = PlanViewModel.tonight(in: sessions)
        let dishes = PlanViewModel.dishes(of: session)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    HStack {
                        Text("Tonight")
                            .tokenFont(.largeTitle)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Kitchen", systemImage: "slider.horizontal.3") { isEditingKitchen = true }
                            .labelStyle(.iconOnly)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .accessibilityLabel("Kitchen equipment")
                    }
                    if let session, !dishes.isEmpty {
                        content(session: session, dishes: dishes)
                    } else {
                        NothingPlanned { openPicker(session) }
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.top, DesignTokens.Spacing.sm)
                .padding(.bottom, 120)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isPicking) {
                AddDishesSheet(recipes: recipes, model: model) {
                    try? model.applyPicks(from: recipes, sessions: sessions, context: context)
                }
            }
            .sheet(isPresented: $isEditingKitchen) { KitchenSheet() }
            .fullScreenCover(item: $cookingSession) { CookingModeView(session: $0) }
            .task {
                // Keep "start now" and late warnings current.
                while !Task.isCancelled {
                    now = Date()
                    try? await Task.sleep(for: .seconds(30))
                }
            }
        }
    }

    @ViewBuilder
    private func content(session: CookSession, dishes: [Recipe]) -> some View {
        let isCooking = session.status == .cooking
        let result = Result { () throws(TimelineProblem) -> TimelinePreview in
            try TimelinePlanner.preview(recipes: dishes, kitchen: KitchenSetup.kitchen(from: equipment), serveAt: session.targetServeAt, now: now)
        }
        switch result {
        case .success(let preview):
            if !isCooking {
                WhenToEatCard(session: session, preview: preview, now: now, model: model)
            }
            Text(summary(preview))
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            TimelineChart(preview: preview)
            Button {
                // Until a step is done, the cook can still pick up the fresh timeline shown here.
                if !isCooking || !session.progress.contains(where: { $0.finishedAt != nil }) {
                    session.progress = []
                    try? model.startCooking(preview, session: session, context: context)
                }
                cookingSession = session
            } label: {
                Text(isCooking ? "Back to cooking" : preview.startsLater(than: now) ? "Start cooking early" : "Start cooking now")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(StickerButtonStyle())
            .padding(.top, DesignTokens.Spacing.sm)
            .onAppear { model.refreshServeTime(of: session, context: context) }
        case .failure(let problem):
            InlineError(message: problem.message)
        }
    }

    /// "Start at 5:47 PM to eat at 7:00 PM · 46 min hands-on".
    private func summary(_ preview: TimelinePreview) -> String {
        let hands = String(localized: "\(preview.handsOnMinutes) min hands-on")
        guard preview.startsLater(than: now) else { return String(localized: "Start now · \(hands)") }
        return String(localized: "Start at \(preview.startAt.formatted(date: .omitted, time: .shortened)) to eat at \(preview.serveAt.formatted(date: .omitted, time: .shortened)) · \(hands)")
    }

    private func openPicker(_ session: CookSession?) {
        model.beginPicking(from: session)
        isPicking = true
    }
}

/// Lanes per dish; solid = hands-on, soft = hands-off; red line = serve time.
struct TimelineChart: View {
    let preview: TimelinePreview

    var body: some View {
        let axis = preview.axis
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            GeometryReader { geo in
                ForEach(axis.ticks, id: \.self) { tick in
                    Text(tick.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                        .tokenFont(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                        .fixedSize()
                        .position(x: x(tick, axis: axis, width: geo.size.width), y: 8)
                }
            }
            .frame(height: 16)
            .padding(.horizontal, 14)
            .accessibilityHidden(true)

            ForEach(Array(preview.lanes.enumerated()), id: \.element.id) { _, lane in
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Text(lane.emoji)
                        Text(lane.title).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textPrimary).lineLimit(1)
                    }
                    GeometryReader { geo in
                        let tint = DishTint.forEmoji(lane.emoji)
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6).fill(DesignTokens.Color.bgSurfaceSecondary)
                            ForEach(lane.bars) { bar in
                                let x0 = x(bar.start, axis: axis, width: geo.size.width)
                                let width = max(x(bar.end, axis: axis, width: geo.size.width) - x0 - 1, 4)
                                let solid = min(max(x(bar.handsOnEnd, axis: axis, width: geo.size.width) - x0, 3), width)
                                ZStack(alignment: .leading) {
                                    tint.softColor
                                    tint.solidColor.frame(width: solid)
                                    if width >= 34 {
                                        Text(bar.label)
                                            .tokenFont(.caption)
                                            .foregroundStyle(solid >= width - 2 ? DesignTokens.Color.textOnAccent : tint.solidColor)
                                            .lineLimit(1)
                                            .padding(.leading, solid < 24 ? solid + 4 : 5)
                                    }
                                }
                                .frame(width: width, height: 26)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .offset(x: x0)
                            }
                        }
                    }
                    .frame(height: 26)
                    .padding(.horizontal, 14)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(laneDescription(lane))
            }

            HStack(spacing: DesignTokens.Spacing.lg) {
                legend(DesignTokens.Color.dish2, String(localized: "Hands-on"))
                legend(DesignTokens.Color.dish2Soft, String(localized: "Hands-off"))
                legend(DesignTokens.Color.accentPrimary, String(localized: "Serve \(preview.serveAt.formatted(date: .omitted, time: .shortened))"), width: 3)
            }
            .accessibilityHidden(true)
        }
        .padding(DesignTokens.Spacing.lg)
        .overlay(alignment: .topLeading) {
            GeometryReader { geo in
                let inner = geo.size.width - 2 * (DesignTokens.Spacing.lg + 14)
                Rectangle()
                    .fill(DesignTokens.Color.accentPrimary)
                    .frame(width: 2)
                    .padding(.top, 44)
                    .padding(.bottom, 40)
                    .offset(x: DesignTokens.Spacing.lg + 14 + x(preview.serveAt, axis: axis, width: inner) - 1)
            }
            .accessibilityHidden(true)
        }
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
    }

    private func x(_ date: Date, axis: (start: Date, end: Date, ticks: [Date]), width: CGFloat) -> CGFloat {
        let span = axis.end.timeIntervalSince(axis.start)
        guard span > 0 else { return 0 }
        return CGFloat(date.timeIntervalSince(axis.start) / span) * width
    }

    private func legend(_ color: Color, _ text: String, width: CGFloat = 14) -> some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: width, height: 10)
            Text(text).tokenFont(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
        }
    }

    private func laneDescription(_ lane: TimelinePreview.Lane) -> String {
        let steps = lane.bars.map { String(localized: "\($0.label) at \($0.start.formatted(date: .omitted, time: .shortened))") }
        return "\(lane.title): " + steps.joined(separator: ", ")
    }
}

/// Equipment counts the scheduler plans around. Figma: Sheet/Kitchen.
struct KitchenSheet: View {
    @Query private var equipment: [Equipment]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let counts = KitchenSetup.counts(from: equipment)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    Text("CookFlow plans around what you have, so two dishes never need the same burner at once.")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    VStack(spacing: 0) {
                        ForEach(EquipmentKind.allCases, id: \.self) { kind in
                            HStack(spacing: DesignTokens.Spacing.md) {
                                Text(kind.emoji).font(.system(size: 20)).accessibilityHidden(true)
                                Text(kind.settingsTitle).tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                                Spacer()
                                PillStepper(
                                    label: kind.settingsTitle,
                                    value: Binding(
                                        get: { counts[kind] ?? 0 },
                                        set: { KitchenSetup.setCount($0, for: kind, existing: equipment, in: context) }
                                    ),
                                    range: KitchenSetup.countRange
                                ) { "\($0)" }
                            }
                            .padding(.horizontal, DesignTokens.Spacing.lg)
                            .padding(.vertical, DesignTokens.Spacing.sm)
                            if kind != EquipmentKind.allCases.last {
                                Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
                            }
                        }
                    }
                    .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle("Kitchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
            .tint(DesignTokens.Color.accentPrimary)
        }
    }
}

extension DishTint {
    var solidColor: Color {
        switch self {
        case .one: DesignTokens.Color.dish1
        case .two: DesignTokens.Color.dish2
        case .three: DesignTokens.Color.dish3
        case .four: DesignTokens.Color.dish4
        }
    }
}
