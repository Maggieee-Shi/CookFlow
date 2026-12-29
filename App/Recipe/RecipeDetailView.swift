import CookFlowCore
import SwiftData
import SwiftUI

/// A recipe, scaled to the chosen servings. Figma: Screen/RecipeDetail.
struct RecipeDetailView: View {
    @State private var model: RecipeDetailViewModel
    @State private var shareImage: Image?
    @State private var addError: String?
    @State private var isEditing = false
    @State private var swapping: SwapRequest?
    @State private var isAskingMidCook = false
    @Environment(\.cookingAlerts) private var alerts
    @Query private var sessions: [CookSession]
    @Environment(\.modelContext) private var context

    init(recipe: Recipe) {
        _model = State(initialValue: RecipeDetailViewModel(recipe: recipe))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CoverView(cover: model.recipe.cover, tint: DishTint.forEmoji(model.recipe.emoji), emojiSize: 110)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .clipped()
                details
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(DesignTokens.Color.textPrimary)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil") { isEditing = true }
                    .tint(DesignTokens.Color.textPrimary)
            }
            if let shareImage {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareImage, preview: SharePreview(model.recipe.title, image: shareImage)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .tint(DesignTokens.Color.textPrimary)
                    .accessibilityLabel("Share recipe card")
                }
            }
        }
        .task(id: model.recipe.title) { shareImage = ShareCardRenderer.image(for: model.recipe, minutes: model.minutes) }
        .sheet(isPresented: $isEditing, onDismiss: { model = RecipeDetailViewModel(recipe: model.recipe) }) {
            RecipeEditorView(recipe: model.recipe)
        }
        .sheet(item: $swapping) { request in
            SwapSheet(request: request) { swap, always in model.setSwap(swap, always: always, at: request.id, session: plannedSession, context: context) }
        }
        .alert("Couldn't add to tonight", isPresented: .constant(addError != nil)) {
            Button("OK") { addError = nil }
        } message: {
            Text(addError ?? "")
        }
        .modifier(MidCookQuestion(
            isAsking: $isAskingMidCook, dish: model.recipe.title, needsWorkAhead: MidCook.needsWorkAhead(model.recipe.orderedSteps.map { StepDraft($0) }),
            session: MidCook.session(in: sessions), onChoose: add
        ))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            Text(model.recipe.title)
                .tokenFont(.largeTitle)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: DesignTokens.Spacing.lg) {
                if let minutes = model.minutes {
                    Label(StepMeta.duration(minutes), systemImage: "clock").labelStyle(CompactLabelStyle())
                }
                Label("\(model.recipe.servings) servings", systemImage: "person.2").labelStyle(CompactLabelStyle())
            }
            .tokenFont(.subheadline)
            .foregroundStyle(DesignTokens.Color.textSecondary)

            switch model.origin {
            case .site, .ai: OriginPill(origin: model.origin)
            case .starter, .yours: EmptyView()
            }

            addButton

            if let cooked = model.cookedText {
                CookedRow(title: cooked, photos: model.cookedPhotos, recipe: model.recipe)
                    .padding(.top, DesignTokens.Spacing.sm)
            }

            HStack {
                Text("Ingredients")
                    .tokenFont(.title3)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ServingsStepper(model: model)
            }
            .padding(.top, DesignTokens.Spacing.sm)

            SwappableIngredients(rows: swapRows) { index in
                let one = model.recipe.orderedIngredients[index]
                swapping = SwapRequest(
                    id: index,
                    ingredient: IngredientDraft(name: one.name, emoji: one.emoji, quantity: one.quantity, unit: one.unit, category: one.category, swaps: one.swaps),
                    dish: model.recipe.title, scale: model.scale
                )
            } onUndo: { model.setSwap(nil, at: $0, session: plannedSession, context: context) }

            Text("Steps")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, DesignTokens.Spacing.sm)

            ForEach(model.stepRows(session: plannedSession)) { StepCard(row: $0) }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.xl)
        .padding(.bottom, DesignTokens.Spacing.xxl)
    }

    private var plannedSession: CookSession? { model.isInTonight(sessions) ? RecipeDetailViewModel.tonightSession(in: sessions) : nil }

    private var swapRows: [SwappableIngredients.Row] {
        zip(model.ingredientRows, model.recipe.orderedIngredients).map { row, one in
            .init(id: row.id, emoji: row.emoji, name: row.name, amount: AmountFormatter.format(quantity: one.quantity, unit: one.unit, scale: model.scale),
                  isOptional: one.isOptional, swap: model.swap(for: one, session: plannedSession), scale: model.scale)
        }
    }

    private func add(_ midCook: MidCookChoice?) {
        let stopped = midCook == .startNew ? sessions.filter { $0.status == .cooking }.map(\.id) : []
        do {
            switch try model.addToTonight(sessions: sessions, midCook: midCook, context: context) {
            case .alreadyCooking: isAskingMidCook = true
            case .full: addError = String(localized: "Tonight already has \(RecipeDetailViewModel.maxDishesTonight) dishes.")
            case .added, .alreadyAdded: alerts.end(stopped)
            }
        } catch { addError = error.localizedDescription }
    }

    @ViewBuilder private var addButton: some View {
        if model.isInTonight(sessions) {
            Label("In tonight's plan", systemImage: "checkmark")
                .frame(maxWidth: .infinity)
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentHighlight)
                .frame(minHeight: 50)
                .sticker(Capsule(), fill: DesignTokens.Color.accentHighlightSoft, shadowOffset: 0)
        } else {
            Button { add(nil) } label: {
                Text("Add to tonight").frame(maxWidth: .infinity)
            }
            .buttonStyle(StickerButtonStyle())
        }
    }
}

/// "− 4 servings +". Figma: Stepper.
private struct ServingsStepper: View {
    let model: RecipeDetailViewModel

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Button { model.decreaseServings() } label: { Image(systemName: "minus") }
                .disabled(!model.canDecreaseServings)
            Text(model.servingsText)
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .monospacedDigit()
            Button { model.increaseServings() } label: { Image(systemName: "plus") }
                .disabled(!model.canIncreaseServings)
        }
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(DesignTokens.Color.accentPrimary)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(DesignTokens.Color.bgSurfaceSecondary, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Servings")
        .accessibilityValue(model.servingsText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.increaseServings()
            case .decrement: model.decreaseServings()
            @unknown default: break
            }
        }
    }
}

/// Numbered step with its timing, how to tell it's done, and why it matters.
/// Figma: step card on Screen/RecipeCheck.
struct StepCard: View {
    let row: RecipeDetailViewModel.StepRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text("\(row.number)")
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(width: 28, height: 28)
                    .background(DesignTokens.Color.accentSoft, in: Circle())
                Text(row.meta)
                    .tokenFont(.footnote)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Spacer(minLength: 0)
                if row.isAhead { TagPill(text: String(localized: "Do ahead")) }
            }
            Text(row.text)
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            StepReasons(doneWhen: row.doneWhen, why: row.why)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let text = row.text.trimmingCharacters(in: CharacterSet(charactersIn: ".。 "))
        var parts = [String(localized: "Step \(row.number). \(text). \(row.meta)")]
        if row.isAhead { parts.append(String(localized: "Do ahead")) }
        if !row.doneWhen.isEmpty { parts.append(String(localized: "Done when: \(row.doneWhen)")) }
        if !row.why.isEmpty { parts.append(String(localized: "Why: \(row.why)")) }
        return parts.joined(separator: ". ")
    }
}

/// "Done when: …" and "Why: …" under a step.
struct StepReasons: View {
    let doneWhen: String
    let why: String

    var body: some View {
        if !doneWhen.isEmpty {
            Text("Done when: \(doneWhen)")
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.accentHighlight)
                .fixedSize(horizontal: false, vertical: true)
        }
        if !why.isEmpty {
            Text("Why: \(why)")
                .tokenFont(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A small green label: "Do ahead", "From Serious Eats".
struct TagPill: View {
    let text: String
    var fill = DesignTokens.Color.accentHighlightSoft

    var body: some View {
        Text(text)
            .tokenFont(.caption)
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.xs)
            .background(fill, in: Capsule())
    }
}

#if DEBUG
#Preview {
    let container = PreviewStore.sample()
    let recipe = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?.first { $0.title.contains("pork") }
    return NavigationStack {
        if let recipe { RecipeDetailView(recipe: recipe) }
    }
    .modelContainer(container)
}
#endif

/// "Cooked 3 times" and the photos from each cook. Figma: Screen/RecipeDetail (cooked).
private struct CookedRow: View {
    let title: String
    let photos: [CookedPhoto]
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .tokenFont(.title3)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                NavigationLink("See all") { DiaryView(recipe: recipe) }
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .accessibilityHint("Opens every meal with this dish in the diary")
            }
            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
                        ForEach(photos) { photo in
                            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                                Color.clear
                                    .frame(width: 104, height: 104)
                                    .overlay {
                                        if let image = UIImage(data: photo.image) {
                                            Image(uiImage: image).resizable().scaledToFill()
                                        }
                                    }
                                    .sticker(cornerRadius: DesignTokens.Radius.md)
                                Text(photo.takenAt, format: .dateTime.month(.abbreviated).day())
                                    .tokenFont(.caption)
                                    .foregroundStyle(DesignTokens.Color.textSecondary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Photo from \(photo.takenAt.formatted(date: .abbreviated, time: .omitted))")
                        }
                    }
                    .padding(.bottom, DesignTokens.Sticker.shadowOffset)
                }
            }
        }
    }
}
