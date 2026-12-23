import Foundation
import Observation
import SwiftUI

/// Reads text aloud. Returns when it has finished (or was stopped).
@MainActor
protocol StepSpeaking: AnyObject {
    func speak(_ text: String) async
    func stop()
}

/// Something heard. `start` and `end` are seconds since listening began. The words of
/// one utterance arrive several times as the recogniser changes its mind.
struct HeardPhrase: Equatable, Sendable {
    let text: String
    let start: TimeInterval
    let end: TimeInterval
    let isFinal: Bool
}

enum VoiceProblem: LocalizedError, Equatable {
    case microphoneOff, unsupported, failed

    var errorDescription: String? {
        switch self {
        case .microphoneOff: String(localized: "CookFlow can't hear you. Allow the microphone in Settings. Steps are still read aloud.")
        case .unsupported: String(localized: "Voice commands aren't available on this iPhone. Steps are still read aloud, and Siri still works.")
        case .failed: String(localized: "Listening stopped. Turn hands-free off and on to try again.")
        }
    }
}

/// Turns speech into text on the device.
@MainActor
protocol VoiceListening: AnyObject {
    /// Asks for the microphone if needed. The stream ends when listening stops.
    func start() async throws(VoiceProblem) -> AsyncStream<HeardPhrase>
    /// Drops sound while CookFlow itself is speaking.
    func setMuted(_ muted: Bool)
    func stop()
}

/// Hands-free mode: reads steps aloud and listens for commands.
@MainActor
@Observable
final class HandsFreeModel {
    enum State: Equatable {
        case off, starting, listening, speaking
        /// Speaks but can't hear.
        case speakOnly(VoiceProblem)
    }

    private(set) var state = State.off
    /// The last command that was understood, to show on screen.
    private(set) var lastHeard: String?
    /// Carries out a command and returns what to say; nil to say nothing.
    var onCommand: ((CookingCommand) -> String?)?

    @ObservationIgnored private let speaker: any StepSpeaking
    @ObservationIgnored private let listener: any VoiceListening
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let settle: Duration
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    @ObservationIgnored private var speechTask: Task<Void, Never>?
    @ObservationIgnored private var speechCount = 0
    @ObservationIgnored private var problem: VoiceProblem?
    /// Everything heard up to here has been dealt with; the same words arriving again
    /// must not count twice.
    @ObservationIgnored private var handledThrough: TimeInterval = 0
    @ObservationIgnored private var heardThrough: TimeInterval = 0

    static let defaultsKey = "cookflow.handsFree"

    /// `settle`: how long unfinished words must stay the same before they count.
    init(speaker: any StepSpeaking, listener: any VoiceListening, defaults: UserDefaults = .standard, settle: Duration = .milliseconds(700)) {
        self.speaker = speaker
        self.listener = listener
        self.defaults = defaults
        self.settle = settle
    }

    var isOn: Bool { state != .off }
    /// Whether the cook left it on last time.
    var wasOn: Bool { defaults.bool(forKey: Self.defaultsKey) }

    func turnOn() async {
        guard state == .off else { return }
        defaults.set(true, forKey: Self.defaultsKey)
        await startListening()
    }

    func turnOff() {
        defaults.set(false, forKey: Self.defaultsKey)
        suspend()
    }

    /// Stops for now (the app went to the background, or cooking mode closed) without
    /// forgetting that hands-free is on.
    func suspend() {
        guard state != .off else { return }
        state = .off
        listenTask?.cancel()
        settleTask?.cancel()
        speechTask?.cancel()
        speechTask = nil
        speaker.stop()
        listener.stop()
        lastHeard = nil
    }

    /// Reads something aloud after anything already being read.
    func say(_ text: String) {
        guard isOn else { return }
        speechCount += 1
        let turn = speechCount
        let previous = speechTask
        settleTask?.cancel()
        listener.setMuted(true)
        if state == .listening { state = .speaking }
        speechTask = Task { [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled, isOn else { return }
            await speaker.speak(text)
            guard !Task.isCancelled, isOn, turn == speechCount else { return }
            // Anything heard so far may have been CookFlow's own voice.
            handledThrough = max(handledThrough, heardThrough)
            listener.setMuted(false)
            if state == .speaking { state = .listening }
        }
    }

    /// Lets the cook hear a voice they just picked, whether or not hands-free is on.
    func tryVoice() {
        let sample = String(localized: "Hi! I'll read you each step while you cook.")
        speaker.stop()
        if isOn { say(sample) } else { Task { await speaker.speak(sample) } }
    }

    /// Waits for everything being read aloud; for tests.
    func finishSpeaking() async { await speechTask?.value }

    private func startListening() async {
        state = .starting
        handledThrough = 0
        heardThrough = 0
        problem = nil
        do {
            let phrases = try await listener.start()
            // Turned off while the microphone question was on screen.
            guard state != .off else { listener.stop(); return }
            state = .listening
            listenTask = Task { [weak self] in
                for await phrase in phrases {
                    guard let self, !Task.isCancelled else { return }
                    hear(phrase)
                }
                guard let self, !Task.isCancelled, isOn else { return }
                state = .speakOnly(.failed)
            }
        } catch {
            guard state != .off else { return }
            state = .speakOnly(error)
        }
    }

    func hear(_ phrase: HeardPhrase) {
        heardThrough = max(heardThrough, phrase.end)
        guard state == .listening, phrase.start >= handledThrough || handledThrough == 0 else { return }
        settleTask?.cancel()
        guard let command = CookingCommand.parse(phrase.text) else { return }
        if phrase.isFinal {
            handle(command, phrase)
        } else {
            settleTask = Task { [weak self, settle] in
                try? await Task.sleep(for: settle)
                guard !Task.isCancelled, let self, state == .listening else { return }
                handle(command, phrase)
            }
        }
    }

    private func handle(_ command: CookingCommand, _ phrase: HeardPhrase) {
        handledThrough = max(phrase.end, heardThrough)
        lastHeard = phrase.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if command == .stopListening {
            turnOff()
            return
        }
        if let reply = onCommand?(command) { say(reply) }
    }
}

/// Fakes for tests, previews and the UI test.
@MainActor
final class RecordingSpeaker: StepSpeaking {
    private(set) var spoken: [String] = []
    func speak(_ text: String) async { spoken.append(text) }
    func stop() {}
}

@MainActor
final class ScriptedListener: VoiceListening {
    var problem: VoiceProblem?
    private(set) var isMuted = false
    private(set) var isRunning = false
    private var continuation: AsyncStream<HeardPhrase>.Continuation?

    init(problem: VoiceProblem? = nil) { self.problem = problem }

    func start() async throws(VoiceProblem) -> AsyncStream<HeardPhrase> {
        if let problem { throw problem }
        isRunning = true
        let (stream, continuation) = AsyncStream.makeStream(of: HeardPhrase.self)
        self.continuation = continuation
        return stream
    }
    func setMuted(_ muted: Bool) { isMuted = muted }
    func stop() {
        isRunning = false
        continuation?.finish()
    }
}
