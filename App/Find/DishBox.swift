import Observation
import SwiftUI

/// "What do you want to cook today?": type or say a dish, or paste a link.
/// Figma: Screen/Cook (start).
struct DishBox: View {
    /// Dishes are planned already, so the box asks for more.
    var isPlanned = false
    /// What was typed or said, which may name several dishes.
    let onDish: (String) -> Void
    let onLink: (URL) -> Void
    @State private var text = ""
    @State private var listener = DishListener.forApp()

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(isPlanned ? "Anything else to add?" : "What do you want to cook today?")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "magnifyingglass").foregroundStyle(DesignTokens.Color.textSecondary).accessibilityHidden(true)
                TextField("A dish, or paste a link", text: listener.isListening ? .constant(listener.heard) : $text)
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { submit(text) }
                    .accessibilityIdentifier("dishField")
                Button {
                    if listener.isListening { listener.finish() } else { Task { await listener.start { submit($0) } } }
                } label: {
                    Image(systemName: listener.isListening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DesignTokens.Color.accentPrimary)
                        .frame(width: 32, height: 32)
                        .background(DesignTokens.Color.accentSoft, in: Circle())
                        .frame(width: 44, height: 44)
                        .symbolEffect(.pulse, isActive: listener.isListening)
                }
                .accessibilityLabel(listener.isListening ? "Stop listening" : "Say a dish")
            }
            .padding(.leading, DesignTokens.Spacing.md)
            .padding(.trailing, DesignTokens.Spacing.xs)
            .frame(minHeight: 50)
            .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
            if listener.isListening {
                Text("Listening. Say something like “chicken fried rice”.").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            if let problem = listener.problem { InlineError(message: problem) }
        }
        .padding(DesignTokens.Spacing.lg)
        .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
        .onDisappear { listener.cancel() }
    }

    private func submit(_ words: String) {
        if let link = RecipePageReader.link(in: words) {
            onLink(link)
        } else {
            guard !DishName.key(words).isEmpty else { return }
            onDish(words)
        }
        text = ""
    }
}

/// Listens for one dish name, and stops by itself after a short silence.
@MainActor
@Observable
final class DishListener {
    private(set) var isListening = false
    private(set) var heard = ""
    private(set) var problem: String?
    @ObservationIgnored private let listener: any VoiceListening
    @ObservationIgnored private let silence: Duration
    @ObservationIgnored private var silenceTask: Task<Void, Never>?
    @ObservationIgnored private var onHeard: ((String) -> Void)?

    init(listener: any VoiceListening, silence: Duration = .milliseconds(1600)) {
        self.listener = listener
        self.silence = silence
    }

    static func forApp() -> DishListener {
        DishListener(listener: UITestMode.isOn ? ScriptedListener() : DeviceVoiceListener(expecting: []))
    }

    func start(_ onHeard: @escaping (String) -> Void) async {
        guard !isListening else { return }
        isListening = true
        heard = ""
        problem = nil
        self.onHeard = onHeard
        do {
            // Finished phrases stay; the one being said keeps changing.
            var finished = ""
            for await phrase in try await listener.start() {
                guard isListening else { break }
                heard = finished + phrase.text
                if phrase.isFinal { finished = heard + " " }
                silenceTask?.cancel()
                silenceTask = Task { [weak self, silence] in
                    try? await Task.sleep(for: silence)
                    if !Task.isCancelled { self?.finish() }
                }
            }
            if isListening { finish() }
        } catch {
            isListening = false
            problem = switch error {
            case .microphoneOff: String(localized: "Allow the microphone in Settings to say a dish, or type it.")
            case .unsupported, .failed: String(localized: "Couldn't listen just now. Type the dish instead.")
            }
        }
    }

    /// Uses what was heard so far.
    func finish() {
        guard isListening else { return }
        let words = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        let report = onHeard
        cancel()
        if !words.isEmpty { report?(words) }
    }

    func cancel() {
        guard isListening else { return }
        isListening = false
        silenceTask?.cancel()
        listener.stop()
        onHeard = nil
        heard = ""
    }
}
