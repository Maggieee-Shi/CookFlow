import SwiftUI

/// Turns hands-free on, and shows what it is doing. Figma: "Listening" on
/// Screen/CookingMode (hands-free).
struct HandsFreeCard: View {
    let model: HandsFreeModel

    var body: some View {
        if model.isOn {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.accentHighlight)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                    Text(detail).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button { model.turnOff() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Turn off hands-free")
            }
            .padding(.leading, DesignTokens.Spacing.lg)
            .padding(.trailing, DesignTokens.Spacing.xs)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.accentHighlightSoft)
        } else {
            Button { Task { await model.turnOn() } } label: {
                Label("Go hands-free", systemImage: "mic")
                    .labelStyle(CompactLabelStyle())
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.accentHighlight)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(DesignTokens.Color.accentHighlightSoft, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Reads steps aloud and listens for “I'm done”")
        }
    }

    private var icon: String {
        switch model.state {
        case .speaking: "speaker.wave.2.fill"
        case .speakOnly: "mic.slash"
        default: "mic"
        }
    }

    private var title: String {
        switch model.state {
        case .off, .starting: "Getting ready…"
        case .listening: "Listening"
        case .speaking: "Speaking"
        case .speakOnly: "Reading steps aloud"
        }
    }

    private var detail: String {
        if case .speakOnly(let problem) = model.state { return problem.errorDescription ?? "" }
        if let heard = model.lastHeard { return "Heard “\(heard)”" }
        return "Say “I’m done”, “what’s next” or “add 5 minutes”"
    }
}
