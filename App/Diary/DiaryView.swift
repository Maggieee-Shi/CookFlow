import CookFlowCore
import SwiftData
import SwiftUI

/// Every finished meal, newest first, grouped by month. With a recipe, only the meals
/// that included it (the recipe's "See all").
/// Figma: Screen/Diary, Screen/Diary (empty).
struct DiaryView: View {
    var recipe: Recipe?
    /// Opens the Plan tab from the empty state; nil hides the button.
    var onPlan: (() -> Void)?
    @Query private var sessions: [CookSession]

    var body: some View {
        let entries = Diary.entries(from: sessions, recipe: recipe)
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                header(count: entries.count)
                if entries.isEmpty {
                    DiaryEmpty(onPlan: onPlan)
                } else {
                    ForEach(Diary.sections(entries)) { section in
                        Text(section.title)
                            .tokenFont(.title3)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(section.entries) { DiaryCard(entry: $0) }
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.top, DesignTokens.Spacing.sm)
            .padding(.bottom, 120)
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
    }

    private func header(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(recipe?.title ?? String(localized: "Diary"))
                .tokenFont(recipe == nil ? .largeTitle : .title2)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if count > 0 {
                Text(Diary.countText(count))
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
        }
    }
}

/// One meal: its photo (or its dishes' emoji), date, dishes and note.
private struct DiaryCard: View {
    let entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cover
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .clipped()
            Rectangle().fill(DesignTokens.Color.outline).frame(height: DesignTokens.Sticker.outlineWidth)
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                HStack {
                    Text(entry.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                        .tokenFont(.headline)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Spacer()
                    Text(entry.emojis.joined(separator: " "))
                }
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.md)
        }
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface, shadowOffset: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var cover: some View {
        if let data = entry.photo, let image = UIImage(data: data) {
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
        } else {
            ZStack {
                DishTint.forEmoji(entry.emojis.first ?? "").softColor
                Text(entry.emojis.joined(separator: " ")).font(.system(size: 48))
            }
        }
    }

    private var accessibilityText: String {
        var parts = [entry.date.formatted(date: .complete, time: .omitted), entry.dishTitles.joined(separator: ", ")]
        if !entry.note.isEmpty { parts.append(entry.note) }
        if entry.photo != nil { parts.append(String(localized: "with photo")) }
        return parts.joined(separator: ". ")
    }
}

/// Before the first finished meal. Figma: Screen/Diary (empty).
private struct DiaryEmpty: View {
    let onPlan: (() -> Void)?

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("📸")
                .font(.system(size: 60))
                .frame(width: 128, height: 128)
                .sticker(Circle(), fill: DesignTokens.Color.dish1Soft, shadowOffset: 4)
                .accessibilityHidden(true)
            Text("No meals yet")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text("Finish a meal and snap a photo. It shows up here with its dishes and your note.")
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)
            if let onPlan {
                Button("Plan dinner", action: onPlan)
                    .buttonStyle(StickerButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}

#if DEBUG
#Preview("Diary") {
    DiaryView()
        .modelContainer(PreviewStore.sample())
}

#Preview("Diary empty") {
    DiaryView(onPlan: {})
        .modelContainer(for: CookFlowStore.models, inMemory: true)
}
#endif
