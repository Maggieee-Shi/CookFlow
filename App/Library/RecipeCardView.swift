import CookFlowCore
import SwiftUI
import UIKit

/// A recipe in the library grid: cover, title, total time. Figma: Recipe Card.
struct RecipeCardView: View {
    let item: RecipeCardModel

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            CoverView(cover: item.cover, tint: item.tint, emojiSize: 56)
                .frame(height: 136)
                .frame(maxWidth: .infinity)
                .sticker(cornerRadius: DesignTokens.Radius.md, fill: item.tint.softColor)

            Text(item.title)
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let minutes = item.minutes {
                Label("\(minutes) min", systemImage: "clock")
                    .labelStyle(CompactLabelStyle())
                    .tokenFont(.footnote)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A dish cover: the photo, or the emoji on its soft color.
struct CoverView: View {
    let cover: RecipeCover
    let tint: DishTint
    var emojiSize: CGFloat

    var body: some View {
        switch cover {
        case .photo(let data):
            if let image = UIImage(data: data) {
                Color.clear.overlay {
                    Image(uiImage: image).resizable().scaledToFill()
                }
                .accessibilityHidden(true)
            } else {
                emoji(RecipeCover.fallbackEmoji)
            }
        case .emoji(let value):
            emoji(value)
        }
    }

    private func emoji(_ value: String) -> some View {
        ZStack {
            tint.softColor
            Text(value).font(.system(size: emojiSize))
        }
        .accessibilityHidden(true)
    }
}

/// Icon and text close together, icon slightly smaller than the text.
struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}
