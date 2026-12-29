import CookFlowCore
import RecipeAI
import SwiftData
import SwiftUI

/// The Cook tab: what to cook today, then when to eat and every dish's steps on one
/// timeline, or the meal that is cooking. Figma: Screen/Cook (start), Screen/Cook (tonight, do ahead), Screen/Cook (cooking now), Screen/Timeline. (Named to avoid clashing with SwiftUI's TimelineView.)
struct TonightTimelineView: View {
    /// Opens the Plan tab, once a dish is added there.
    var onAdded: () -> Void = {}
    @Query private var sessions: [CookSession]
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Query private var equipment: [Equipment]
    @Environment(\.modelContext) private var context
    @Environment(\.recipeGenerator) private var generator
    @State private var model = PlanViewModel()
    @State private var finder: DishFinder?
    @State private var path: [Route] = []
    @State private var pageToOpen: PageToOpen?
    @State private var isEditingKitchen = false
    @State private var now = Date()
    @State private var cookingSession: CookSession?
    @State private var isAskingAhead = false
    @State private var isAskingStop = false
    /// The rest of the dishes asked for join the meal that is cooking, like the first.
    @State private var joinsCooking = false
    @Environment(\.cookingAlerts) private var cookingAlerts
    /// Typed in the other language: asked about before searching.
    @State private var askedInOther: String?
    @Environment(LanguageSetting.self) private var language

    private static let top = "top"

    private enum Route: Hashable { case find(DishRequest), check(RecipeToCheck) }

    private struct PageToOpen: Identifiable {
        let id = UUID()
        let url: URL
    }

    var body: some View {
        let session = PlanViewModel.tonight(in: sessions)
        let dishes = PlanViewModel.dishes(of: session)
        NavigationStack(path: $path) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                        HStack {
                            Text("Cook")
                                .tokenFont(.largeTitle)
                                .foregroundStyle(DesignTokens.Color.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button { language.use(language.current.other) } label: {
                                Text(verbatim: language.current.isChinese ? "English" : "中文")
                                    .tokenFont(.subheadline)
                                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                                    .padding(.horizontal, DesignTokens.Spacing.md)
                                    .padding(.vertical, DesignTokens.Spacing.xs)
                                    .background(DesignTokens.Color.accentSoft, in: Capsule())
                                    .frame(minHeight: 44)
                            }
                            .accessibilityLabel(Text(verbatim: language.current.isChinese ? "Switch to English" : "切换到中文"))
                            .accessibilityIdentifier("language")
                            Button("Kitchen", systemImage: "slider.horizontal.3") { isEditingKitchen = true }
                                .labelStyle(.iconOnly)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(DesignTokens.Color.textPrimary)
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Kitchen equipment")
                        }
                        if let session, !dishes.isEmpty, session.status == .cooking {
                            cookingNow(session)
                        }
                        DishBox(isPlanned: !dishes.isEmpty) { ask($0) } onLink: { open($0) }
                        if let session, !dishes.isEmpty, session.status == .cooking {
                            if let preview = TimelinePlanner.cooking(session) { TimelineChart(preview: preview) }
                        } else if let session, !dishes.isEmpty {
                            Text("Tonight")
                                .tokenFont(.title2)
                                .foregroundStyle(DesignTokens.Color.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            content(session: session, dishes: dishes)
                        } else {
                            start
                        }
                    }
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .padding(.top, DesignTokens.Spacing.sm)
                    .padding(.bottom, 120)
                    .id(Self.top)
                }
                // Starting, stopping or adding to a meal changes the top of the screen. (Not
                // `scrollPosition`: it moves as the keyboard opens, which closes it again.)
                .onChange(of: [session?.id.uuidString, session?.statusRaw, "\(dishes.count)"]) { reader.scrollTo(Self.top, anchor: .top) }
                .scrollDismissesKeyboard(.immediately)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .find(let request):
                    FindDishesView(request, hunt: DishHunt(generator: generator)) { check($0) }.id(request)
                case .check(let item): check(item)
                }
            }
            .onChange(of: cookingSession == nil) { now = Date() }
            .onChange(of: path.isEmpty) { _, isEmpty in if isEmpty { joinsCooking = false } }
            .stopCookingQuestion($isAskingStop) {
                if let stopped = try? MidCook.stop(sessions, context: context) { cookingAlerts.end(stopped) }
            }
            .sheet(isPresented: $isEditingKitchen) { KitchenSheet() }
            .fullScreenCover(item: $cookingSession) { CookingModeView(session: $0) }
            .fullScreenCover(item: $pageToOpen) { page in
                if let finder { RecipeWebView(start: page.url, finder: finder) { path.append(.check(RecipeToCheck(draft: $0))) } }
            }
            .task {
                // Keep "start now" and late warnings current.
                while !Task.isCancelled {
                    now = Date()
                    try? await Task.sleep(for: .seconds(30))
                }
            }
        }
        .overlay {
            if path.isEmpty, pageToOpen == nil, let finder, case .working(let title, let message) = finder.phase {
                WorkingOverlay(title: title, message: message) { finder.cancel() }
            }
        }
        .onAppear {
            if finder == nil { finder = DishFinder(generator: generator) }
            // Asked just before the language changed: go on in the new one.
            if let words = language.takeWaitingWords() { path = [.find(DishRequest(words: words))] }
        }
        .alert(
            Self.switchTitle(to: language.current.other), isPresented: Binding { askedInOther != nil } set: { if !$0 { askedInOther = nil } }, presenting: askedInOther
        ) { words in
            Button(other.isChinese ? "换成中文" : "Switch to English") { language.use(language.current.other, thenFind: words) }
            Button(other.isChinese ? "Keep English" : "继续用中文", role: .cancel) {
                language.keepsCurrent = true
                path.append(.find(DishRequest(words: words)))
            }
        } message: { _ in
            Text(verbatim: other.isChinese ? "按钮、食谱和购物清单都会一起变。" : "Buttons, recipes and shopping lists all change.")
        }
    }

    private var other: AppLanguage { language.current.other }

    /// Nothing planned: a few recipes to tap. Figma: Screen/Cook (start).
    @ViewBuilder private var start: some View {
        if !recipes.isEmpty {
            Text("From your recipes")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            DishRows(rows: recipes.prefix(3).map { recipe in
                DishRow(id: recipe.id.uuidString, emoji: recipe.emoji, title: recipe.title, detail: recipe.totalMinutes().map(StepMeta.duration) ?? "") {
                    path.append(.check(RecipeToCheck(draft: RecipeDraft(recipe: recipe), recipeID: recipe.id)))
                }
            })
        }
        Text("Nothing planned for tonight yet. Add a dish and it shows up here.")
            .tokenFont(.footnote)
            .foregroundStyle(DesignTokens.Color.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    /// Always in the language that is offered, for someone who can't read the current one.
    private static func switchTitle(to other: AppLanguage) -> Text {
        Text(verbatim: other.isChinese ? "要把 CookFlow 换成中文吗？" : "Switch CookFlow to English?")
    }

    /// What the cook typed or said. Everything on screen should be in one language, so
    /// typing in the other one asks first, until the cook says to keep this one.
    private func ask(_ words: String) {
        if !language.keepsCurrent, let typed = AppLanguage.typed(words), typed.isChinese != language.current.isChinese {
            askedInOther = words
        } else {
            path.append(.find(DishRequest(words: words)))
        }
    }

    /// Checks the first of these recipes, with the others waiting.
    private func check(_ items: [RecipeToCheck]) {
        guard var first = items.first else { return }
        first.waiting = Array(items.dropFirst())
        path = [.check(first)]
    }

    private func check(_ item: RecipeToCheck) -> some View {
        RecipeCheckView(item, recipes: recipes, joinsCooking: joinsCooking) { choice in
            joinsCooking = choice == .join
            if item.waiting.isEmpty {
                path = []
                // Added to a meal on the stove: stay here, with its new timeline.
                if choice != .join { onAdded() }
            } else { check(item.waiting) }
        } onFindAnother: {
            let dish = item.query.isEmpty ? item.draft.title : item.query
            path = [.find(DishRequest(words: dish, dishes: [dish], seen: item.seen.union([item.origin].compactMap(\.self)), waiting: item.waiting))]
        } onEdited: { recipe in
            path[path.count - 1] = .check(RecipeToCheck(draft: RecipeDraft(recipe: recipe), recipeID: recipe.id, query: item.query, waiting: item.waiting))
        }
        .id(item)
    }

    private func open(_ link: URL) {
        guard let finder else { return }
        Task {
            if let draft = await finder.read(link) {
                path.append(.check(RecipeToCheck(draft: draft)))
            } else if case .failed = finder.phase {
                // Some sites only answer a real browser, and some have no recipe: show the page.
                pageToOpen = PageToOpen(url: link)
            }
        }
    }

    @ViewBuilder
    private func cookingNow(_ session: CookSession) -> some View {
        Text("Cooking now")
            .tokenFont(.title2)
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
        let original = CookingReplanner().originalServeAt(session, kitchen: KitchenSetup.kitchen(from: equipment))
        CookingNowCard(snapshot: CookingSnapshot(session: session, now: now, originalServeAt: original)) {
            cookingSession = session
        } onStop: { isAskingStop = true }
    }

    @ViewBuilder
    private func content(session: CookSession, dishes: [Recipe]) -> some View {
        let result = Result { () throws(TimelineProblem) -> TimelinePreview in
            try TimelinePlanner.preview(recipes: dishes, kitchen: KitchenSetup.kitchen(from: equipment), serveAt: session.targetServeAt, now: now, ahead: session.aheadDecisions)
        }
        switch result {
        case .success(let preview):
            let undecided = AheadPlan.undecided(in: dishes, decisions: session.aheadDecisions, cookingStartsAt: preview.startAt)
            ForEach(undecided) { DoAheadCard(task: $0, session: session, now: now, model: model) }
            ForEach(AheadPlan.decided(in: dishes, decisions: session.aheadDecisions), id: \.recipe.id) {
                AheadDecidedRow(recipe: $0.recipe, decision: $0.decision, session: session, model: model)
            }
            WhenToEatCard(session: session, preview: preview, now: now, model: model)
            Text(summary(preview))
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            TimelineChart(preview: preview)
            Button {
                if undecided.isEmpty { start(session, preview: preview) } else { isAskingAhead = true }
            } label: {
                Text(preview.startsLater(than: now) ? "Start cooking early" : "Start cooking now")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(StickerButtonStyle())
            .padding(.top, DesignTokens.Spacing.sm)
            .onAppear { model.refreshServeTime(of: session, context: context) }
            .confirmationDialog(
                "Did you do the ahead steps for \(undecided.map(\.dish).formatted(.list(type: .and).locale(AppLanguage.current.locale)))?", isPresented: $isAskingAhead, titleVisibility: .visible
            ) {
                Button("Yes, start cooking") { decideAndStart(.done, undecided, session: session, dishes: dishes) }
                if !undecided.isEmpty, undecided.allSatisfy({ $0.quickMinutes != nil }) {
                    Button("No, use the quick version") { decideAndStart(.quick, undecided, session: session, dishes: dishes) }
                }
            }
        case .failure(let problem):
            InlineError(message: problem.message)
        }
    }

    private func decideAndStart(_ decision: AheadChoice.Decision, _ tasks: [AheadTask], session: CookSession, dishes: [Recipe]) {
        for task in tasks { model.decideAhead(decision, for: task, in: session, context: context) }
        guard let preview = try? TimelinePlanner.preview(
            recipes: dishes, kitchen: KitchenSetup.kitchen(from: equipment), serveAt: session.targetServeAt, now: Date(), ahead: session.aheadDecisions
        ) else { return }
        start(session, preview: preview)
    }

    private func start(_ session: CookSession, preview: TimelinePreview) {
        // One meal at a time: an older one left on the stove would come back later. The
        // new meal's timers replace the old one's outside the app, so nothing to end here.
        _ = try? MidCook.stop(sessions, except: session, context: context)
        session.progress = []
        try? model.startCooking(preview, session: session, context: context)
        cookingSession = session
    }

    /// "Start at 5:47 PM to eat at 7:00 PM · 46 min hands-on".
    private func summary(_ preview: TimelinePreview) -> String {
        let hands = String(localized: "\(preview.handsOnMinutes) min hands-on")
        guard preview.startsLater(than: now) else { return String(localized: "Start now · \(hands)") }
        return String(localized: "Start at \(preview.startAt.formatted(date: .omitted, time: .shortened)) to eat at \(preview.serveAt.formatted(date: .omitted, time: .shortened)) · \(hands)")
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
                    Text(tick.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute().locale(AppLanguage.current.locale)))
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
