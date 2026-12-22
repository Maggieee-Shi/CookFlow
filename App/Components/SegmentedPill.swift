import SwiftUI

/// Two or more choices in one outlined capsule. Figma: "Segmented" on Screen/MealPlan
/// and Screen/Timeline.
struct SegmentedPill<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .tokenFont(.headline)
                        .foregroundStyle(on ? DesignTokens.Color.textPrimary : DesignTokens.Color.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? DesignTokens.Color.accentHighlightSoft : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(DesignTokens.Spacing.xs)
        .sticker(Capsule(), fill: DesignTokens.Color.bgSurfaceSecondary, shadowOffset: 0)
    }
}
