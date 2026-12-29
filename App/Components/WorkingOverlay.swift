import SwiftUI

/// Covers the screen while a recipe is being read or written. Figma: Screen/Capture (drafting).
struct WorkingOverlay: View {
    let title: String
    let message: String
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            DesignTokens.Color.outline.opacity(0.35).ignoresSafeArea()
            VStack(spacing: DesignTokens.Spacing.md) {
                Text("🍳")
                    .font(.system(size: 46))
                    .frame(width: 96, height: 96)
                    .sticker(Circle(), fill: DesignTokens.Color.dish1Soft, shadowOffset: 0)
                    .accessibilityHidden(true)
                Text(title).tokenFont(.title3).foregroundStyle(DesignTokens.Color.textPrimary).multilineTextAlignment(.center)
                Text(message)
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .multilineTextAlignment(.center)
                ProgressView()
                Button("Cancel", action: onCancel)
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.vertical, 28)
            .frame(maxWidth: 300)
            .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface, shadowOffset: 4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}
