import SwiftUI

/// One dish in a list.
struct DishRow: Identifiable {
    let id: String
    let emoji: String
    let title: String
    let detail: String
    let action: () -> Void
}

/// Outlined card of dishes to tap.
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
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
    }
}
