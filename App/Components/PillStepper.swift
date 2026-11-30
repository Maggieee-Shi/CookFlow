import SwiftUI

/// "− 8 min +" capsule stepper from Figma. Adjustable for VoiceOver.
struct PillStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    let format: (Int) -> String

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Button { value = max(value - step, range.lowerBound) } label: { Image(systemName: "minus") }
                .disabled(value <= range.lowerBound)
            Text(format(value))
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .monospacedDigit()
                .frame(minWidth: 56)
            Button { value = min(value + step, range.upperBound) } label: { Image(systemName: "plus") }
                .disabled(value >= range.upperBound)
        }
        .buttonStyle(.borderless)
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(DesignTokens.Color.accentPrimary)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(DesignTokens.Color.bgSurfaceSecondary, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
            }
        }
    }
}

/// Small red line under a field that has a problem.
struct InlineError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .labelStyle(CompactLabelStyle())
            .tokenFont(.footnote)
            .foregroundStyle(DesignTokens.Color.accentPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
