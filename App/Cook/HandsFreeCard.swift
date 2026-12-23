import SwiftUI

/// Turns hands-free on, and shows what it is doing. Figma: "Listening" on
/// Screen/CookingMode (hands-free).
struct HandsFreeCard: View {
    let model: HandsFreeModel
    @State private var isPickingVoice = false

    var body: some View {
        card.sheet(isPresented: $isPickingVoice) { VoiceSheet(model: model) }
    }

    private var voiceButton: some View {
        Button { isPickingVoice = true } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DesignTokens.Color.accentHighlight)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Choose a voice")
    }

    @ViewBuilder
    private var card: some View {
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
                voiceButton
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
            HStack(spacing: DesignTokens.Spacing.sm) {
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
                voiceButton.background(DesignTokens.Color.accentHighlightSoft, in: Circle())
            }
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
        case .off, .starting: String(localized: "Getting ready…")
        case .listening: String(localized: "Listening")
        case .speaking: String(localized: "Speaking")
        case .speakOnly: String(localized: "Reading steps aloud")
        }
    }

    private var detail: String {
        if case .speakOnly(let problem) = model.state { return problem.errorDescription ?? "" }
        if let heard = model.lastHeard { return String(localized: "Heard “\(heard)”") }
        return String(localized: "Say “I’m done”, “what’s next” or “add 5 minutes”")
    }
}
