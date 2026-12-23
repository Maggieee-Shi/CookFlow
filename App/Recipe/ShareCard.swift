import CookFlowCore
import SwiftUI
import UIKit

/// The image a recipe is shared as: cover, title, time and ingredients.
struct ShareCardView: View {
    let title: String
    let cover: RecipeCover
    let tint: DishTint
    let subtitle: String
    let ingredients: [RecipeDetailViewModel.IngredientRow]

    static let maxIngredients = 8

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            CoverView(cover: cover, tint: tint, emojiSize: 96)
                .frame(height: 200)
                .frame(maxWidth: .infinity)
                .sticker(cornerRadius: DesignTokens.Radius.md, fill: tint.softColor)
            Text(title)
                .tokenFont(.title2)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text(subtitle)
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                ForEach(ingredients.prefix(Self.maxIngredients)) { row in
                    HStack {
                        Text("\(row.emoji)  \(row.name)")
                        Spacer()
                        Text(row.amount).foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                }
                if ingredients.count > Self.maxIngredients {
                    Text("+ \(ingredients.count - Self.maxIngredients) more")
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
            Text("Made with CookFlow")
                .tokenFont(.caption)
                .foregroundStyle(DesignTokens.Color.textTertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(width: 360)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface, shadowOffset: 0)
        .padding(DesignTokens.Spacing.lg)
        .background(DesignTokens.Color.bgPrimary)
        .environment(\.colorScheme, .light)
    }
}

@MainActor
enum ShareCardRenderer {
    /// Renders the share card for `recipe` at its own servings.
    static func image(for recipe: Recipe, minutes: Int?) -> Image? {
        uiImage(for: recipe, minutes: minutes).map(Image.init(uiImage:))
    }

    static func uiImage(for recipe: Recipe, minutes: Int?) -> UIImage? {
        let model = RecipeDetailViewModel(recipe: recipe)
        var subtitle = model.servingsText
        if let minutes { subtitle = String(localized: "\(minutes) min") + " · " + subtitle }
        let card = ShareCardView(
            title: recipe.title, cover: recipe.cover, tint: DishTint.forEmoji(recipe.emoji),
            subtitle: subtitle, ingredients: model.ingredientRows
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }
}
