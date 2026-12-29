import CookFlowCore
import SwiftData
import SwiftUI

/// Recipes for a dish: the cook's own, the app's, then the web and AI.
/// Figma: Screen/DishSearch.
struct DishSearchView: View {
    let finder: DishFinder
    let onPick: (RecipeToCheck) -> Void
    @State private var query: String
    @State private var isOnWeb = false
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Environment(\.dismiss) private var dismiss

    init(query: String, finder: DishFinder, onPick: @escaping (RecipeToCheck) -> Void) {
        _query = State(initialValue: query)
        self.finder = finder
        self.onPick = onPick
    }

    var body: some View {
        let results = DishSearch.results(for: query, recipes: recipes)
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                searchField
                if !results.yours.isEmpty {
                    header("Your recipes")
                    DishRows(rows: results.yours.map { recipe in
                        DishRow(id: recipe.id.uuidString, emoji: recipe.emoji, title: recipe.title, detail: detail(recipe)) {
                            onPick(RecipeToCheck(draft: RecipeDraft(recipe: recipe), recipeID: recipe.id, query: query))
                        }
                    })
                }
                if !results.starters.isEmpty {
                    header("CookFlow recipes")
                    DishRows(rows: results.starters.map { dish in
                        DishRow(id: dish.id, emoji: dish.emoji, title: dish.name(.current), detail: detail(dish)) {
                            onPick(RecipeToCheck(draft: dish.draft(.current), query: query))
                        }
                    })
                }
                if results.isEmpty {
                    Text("No saved recipe for this dish yet.").tokenFont(.body).foregroundStyle(DesignTokens.Color.textSecondary)
                    header("Find one")
                } else {
                    header("Not what you want?")
                }
                DishRows(rows: [
                    DishRow(id: "web", emoji: "🌐", title: String(localized: "Search the web"), detail: String(localized: "Pick a recipe page you like")) {
                        finder.clearFailure()
                        isOnWeb = true
                    },
                    DishRow(id: "ai", emoji: "✨", title: String(localized: "Write one with AI"),
                            detail: finder.generator.isAvailable ? String(localized: "Not from a tested recipe") : String(localized: "Needs Apple Intelligence"),
                            isEnabled: finder.generator.isAvailable) {
                        Task { if let draft = await finder.write(query) { onPick(RecipeToCheck(draft: draft, query: query)) } }
                    },
                ])
                if case .failed(let message) = finder.phase, !isOnWeb { InlineError(message: message) }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if !isOnWeb, case .working(let title, let message) = finder.phase { WorkingOverlay(title: title, message: message) { finder.cancel() } }
        }
        .fullScreenCover(isPresented: $isOnWeb) {
            RecipeWebView(start: DishSearch.webSearch(for: query), finder: finder) { draft in
                onPick(RecipeToCheck(draft: draft, query: query))
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(width: 32, height: 44)
            }
            .accessibilityLabel("Back")
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "magnifyingglass").foregroundStyle(DesignTokens.Color.textSecondary).accessibilityHidden(true)
                TextField("A dish", text: $query)
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
            .frame(minHeight: 44)
            .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
        }
    }

    private func header(_ text: LocalizedStringKey) -> some View {
        Text(text).tokenFont(.title3).foregroundStyle(DesignTokens.Color.textPrimary).accessibilityAddTraits(.isHeader)
    }

    private func detail(_ recipe: Recipe) -> String {
        let count = recipe.finishedCooks.count
        let cooked = count == 0 ? nil : count == 1 ? String(localized: "cooked once") : String(localized: "cooked \(count) times")
        return [recipe.totalMinutes().map(StepMeta.duration), recipe.aheadSteps.isEmpty ? nil : String(localized: "Do ahead"), cooked].compactMap(\.self).joined(separator: " · ")
    }

    private func detail(_ dish: StarterDish) -> String {
        let draft = dish.draft(.current)
        return [draft.totalMinutes.map(StepMeta.duration), draft.steps.contains(where: \.isAhead) ? String(localized: "Do ahead") : nil, String(localized: "serves \(dish.servings)")].compactMap(\.self).joined(separator: " · ")
    }
}

struct DishRow: Identifiable {
    let id: String
    let emoji: String
    let title: String
    let detail: String
    var isEnabled = true
    let action: () -> Void
}

/// Outlined card of dishes, or ways to find one.
struct DishRows: View {
    let rows: [DishRow]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                Button(action: row.action) {
                    HStack(spacing: DesignTokens.Spacing.md) {
                        Text(row.emoji)
                            .font(.system(size: 20))
                            .frame(width: 38, height: 38)
                            .background(DishTint.forEmoji(row.emoji).softColor, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                            if !row.detail.isEmpty { Text(row.detail).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: DesignTokens.Spacing.sm)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .padding(.vertical, DesignTokens.Spacing.md)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!row.isEnabled)
                .opacity(row.isEnabled ? 1 : 0.45)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
    }
}
