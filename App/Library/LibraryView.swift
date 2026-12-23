import CookFlowCore
import RecipeAI
import SwiftData
import SwiftUI

/// The recipe library. Figma: Screen/Library and Screen/Library (empty).
struct LibraryView: View {
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Query private var sessions: [CookSession]
    @State private var model = LibraryViewModel()

    @State private var isAddingRecipe = false
    @Environment(\.recipeGenerator) private var generator
    /// Opens tonight's timeline (task 2.6); does nothing until that screen exists.
    var onOpenTonight: () -> Void = {}

    private let columns = [
        GridItem(.flexible(), spacing: DesignTokens.Spacing.lg, alignment: .top),
        GridItem(.flexible(), spacing: DesignTokens.Spacing.lg, alignment: .top),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    header
                    switch model.content(for: recipes) {
                    case .empty:
                        emptyState
                    case .noResults(let query):
                        SearchField(text: $model.searchText)
                        ContentUnavailableView.search(text: query)
                    case .recipes(let items):
                        SearchField(text: $model.searchText)
                        if let tonight = model.tonight(from: sessions) {
                            TonightCard(model: tonight, action: onOpenTonight)
                        }
                        Text("All recipes")
                            .tokenFont(.title3)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                            ForEach(items) { item in
                                NavigationLink(value: item.id) {
                                    RecipeCardView(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.top, DesignTokens.Spacing.sm)
                .padding(.bottom, DesignTokens.Spacing.xxl)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isAddingRecipe) {
                CaptureView(generator: generator)
            }
            .navigationDestination(for: UUID.self) { id in
                if let recipe = recipes.first(where: { $0.id == id }) {
                    RecipeDetailView(recipe: recipe)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Recipes")
                .tokenFont(.largeTitle)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { isAddingRecipe = true } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(StickerCircleButtonStyle())
            .accessibilityLabel("Add recipe")
        }
    }

    private var emptyState: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("🍳")
                .font(.system(size: 64))
                .frame(width: 128, height: 128)
                .sticker(Circle(), fill: DesignTokens.Color.dish1Soft, shadowOffset: 4)
                .accessibilityHidden(true)
            Text("No recipes yet")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text("Snap a dish, scan a menu, or paste a recipe to get started.")
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)
            Button("Add your first recipe") { isAddingRecipe = true }
                .buttonStyle(StickerButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }
}

/// Search field under the title. Figma: Search field.
private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DesignTokens.Color.textTertiary)
                .accessibilityHidden(true)
            TextField("Search recipes and ingredients", text: $text)
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .frame(minHeight: 40)
        .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
    }
}

/// Tonight's planned meal. Figma: Tonight card.
private struct TonightCard: View {
    let model: TonightModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.Spacing.md) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("TONIGHT")
                        .tokenFont(.caption)
                        .foregroundStyle(DesignTokens.Color.accentHighlight)
                    Text(model.emojis.joined(separator: " "))
                        .font(.system(size: 22))
                        .accessibilityHidden(true)
                    Text(summary)
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(DesignTokens.Color.textOnAccent)
                    .frame(width: 44, height: 44)
                    .sticker(Circle(), fill: DesignTokens.Color.accentPrimary)
                    .accessibilityHidden(true)
            }
            .padding(DesignTokens.Spacing.lg)
            .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.accentSoft)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tonight: \(summary)")
        .accessibilityHint("Opens the timeline")
    }

    private var summary: String {
        let dishes = model.dishCount == 1 ? String(localized: "1 dish") : String(localized: "\(model.dishCount) dishes")
        guard let readyAt = model.readyAt else { return String(localized: "\(dishes) planned") }
        return String(localized: "\(dishes) · ready at \(readyAt.formatted(date: .omitted, time: .shortened))")
    }
}

#if DEBUG
#Preview("Library") {
    LibraryView()
        .modelContainer(PreviewStore.sample())
}

#Preview("Library, empty") {
    LibraryView()
        .modelContainer(PreviewStore.empty())
}

#Preview("Library, dark") {
    LibraryView()
        .modelContainer(PreviewStore.sample())
        .preferredColorScheme(.dark)
}
#endif
