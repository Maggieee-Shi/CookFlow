import AppIntents
import SwiftUI

/// Hear and pick the voice that reads steps, and how to use Siri. Figma: Sheet/Voice.
struct VoiceSheet: View {
    let model: HandsFreeModel
    var voices = KitchenVoice.installed(for: .current)
    @State private var picked = KitchenVoice.pickedID(for: .current)
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    if voices.allSatisfy({ $0.quality == 1 }) { BetterVoiceCard() }
                    Text("Tap a voice to hear it.")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    VStack(spacing: 0) {
                        ForEach(voices) { voice in
                            row(voice)
                            if voice != voices.last { Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1) }
                        }
                    }
                    .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
                    Text("With Siri")
                        .tokenFont(.title3)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, DesignTokens.Spacing.sm)
                    Text("Say “Hey Siri, finish this step in CookFlow”. If Siri doesn't understand, open the shortcuts below and check that Siri is on for CookFlow.")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    ShortcutsLink().frame(maxWidth: .infinity)
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle("Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
            .tint(DesignTokens.Color.accentPrimary)
        }
        .presentationDragIndicator(.visible)
    }

    private func row(_ voice: KitchenVoice) -> some View {
        let isOn = voice == KitchenVoice.chosen(from: voices, pickedID: picked)
        return Button {
            KitchenVoice.pick(voice, for: .current)
            picked = voice.id
            model.tryVoice()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "speaker.wave.2.fill")
                    .foregroundStyle(DesignTokens.Color.accentHighlight)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(voice.name).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                    Text(voice.detail).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? DesignTokens.Color.accentHighlight : DesignTokens.Color.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Plays the voice and uses it for steps")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Shown while only the iPhone's basic, robotic voices are installed.
private struct BetterVoiceCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("Get a natural voice").tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
            Text("This iPhone only has its basic voices. Download one marked Premium in Settings › Accessibility › Read & Speak › Voices. It's free, and CookFlow uses it by itself.")
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.lg)
        .background(DesignTokens.Color.accentSoft, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Voice") {
    VoiceSheet(
        model: HandsFreeModel(speaker: RecordingSpeaker(), listener: ScriptedListener()),
        voices: [KitchenVoice(id: "a", name: "Ava", localeCode: "en-US", quality: 3), KitchenVoice(id: "b", name: "Samantha", localeCode: "en-US", quality: 1)]
    )
}
#endif
