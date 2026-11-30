import CookFlowCore
import SwiftUI

/// Recipe detail. Only a placeholder so the library can open it; task 2.4 builds the
/// Figma frame (Screen/RecipeDetail).
struct RecipeDetailView: View {
    let recipe: Recipe

    var body: some View {
        Text(recipe.title)
            .tokenFont(.largeTitle)
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
    }
}
