import CookFlowCore
import SwiftData
import SwiftUI

/// A recipe, scaled to the chosen servings. Figma: Screen/RecipeDetail.
struct RecipeDetailView: View {
    @State private var model: RecipeDetailViewModel
    @State private var shareImage: Image?
    @State private var addError: String?
    @State private var isEditing = false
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
        .alert("Couldn't add to tonight", isPresented: .constant(addError != nil)) {
            Button("OK") { addError = nil }
        } message: {
            Text(addError ?? "")
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            Text(model.recipe.title)
                .tokenFont(.largeTitle)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: DesignTokens.Spacing.lg) {
                if let minutes = model.minutes {
                    Label("\(minutes) min", systemImage: "clock").labelStyle(CompactLabelStyle())
                }
                Label("\(model.recipe.servings) servings", systemImage: "person.2").labelStyle(CompactLabelStyle())
            }
            .tokenFont(.subheadline)
            .foregroundStyle(DesignTokens.Color.textSecondary)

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

            IngredientList(rows: model.ingredientRows)

            Text("Steps")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, DesignTokens.Spacing.sm)

            ForEach(model.stepRows) { StepCard(row: $0) }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.xl)
        .padding(.bottom, DesignTokens.Spacing.xxl)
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
            Button {
                do {
                    if try model.addToTonight(sessions: sessions, context: context) == .full {
                        addError = String(localized: "Tonight already has \(RecipeDetailViewModel.maxDishesTonight) dishes.")
                    }
                } catch {
                    addError = error.localizedDescription
                }
            } label: {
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

/// Outlined card of ingredient rows with emoji stickers. Figma: Ingredients.
struct IngredientList: View {
    let rows: [RecipeDetailViewModel.IngredientRow]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(spacing: DesignTokens.Spacing.md) {
                    Text(row.emoji)
                        .font(.system(size: 17))
                        .frame(width: 32, height: 32)
                        .sticker(Circle(), fill: DesignTokens.Color.bgSurfaceSecondary, outlineWidth: 1.5, shadowOffset: 0)
                        .accessibilityHidden(true)
                    Text(row.name)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    Text(row.amount)
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.md)
                .accessibilityElement(children: .combine)
                if row.id != rows.last?.id {
                    Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
                }
            }
        }
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
    }
}

/// Numbered step with its timing. Figma: Step Card.
struct StepCard: View {
    let row: RecipeDetailViewModel.StepRow

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            Text("\(row.number)")
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(width: 28, height: 28)
                .sticker(Circle(), fill: DesignTokens.Color.accentSoft, outlineWidth: 1.5, shadowOffset: 0)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(row.text)
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(row.meta)
                    .tokenFont(.footnote)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(row.number). \(row.text). \(row.meta)")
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
