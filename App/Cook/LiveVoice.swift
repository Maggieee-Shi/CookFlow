import AVFoundation
import Speech
import Synchronization

/// Reads steps with the best voice on the phone, or the one the cook picked.
@MainActor
final class SystemSpeaker: NSObject, StepSpeaking, AVSpeechSynthesizerDelegate {
    // Made on first use: SwiftUI may create this object more often than it is needed.
    private lazy var synthesizer: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
        return synthesizer
    }()
    private var waiting: CheckedContinuation<Void, Never>?
    private var sentencesLeft = 0

    func speak(_ text: String) async {
        let sentences = VoiceLanguage.sentences(in: text, app: .current)
        guard !sentences.isEmpty else { return }
        await withCheckedContinuation { continuation in
            finish()
            waiting = continuation
            sentencesLeft = sentences.count
            for sentence in sentences {
                let utterance = AVSpeechUtterance(string: sentence.text)
                utterance.voice = KitchenVoice.voice(for: sentence.language)
                // A touch slower and brighter than the default, with room to breathe
                // between the dish, the step and the time.
                utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.96
                utterance.pitchMultiplier = 1.06
                utterance.postUtteranceDelay = 0.25
                synthesizer.speak(utterance)
            }
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        sentencesLeft = 0
        waiting?.resume()
        waiting = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.sentencesLeft -= 1
            if self.sentencesLeft <= 0 { self.finish() }
        }
    }
}

/// Listens through the microphone with Apple's on-device speech recognition. Sound is
/// used as it arrives and never saved or sent.
@MainActor
final class DeviceVoiceListener: VoiceListening {
    private let expected: [String]
    private lazy var engine = AVAudioEngine()
    private let muted = MuteSwitch()
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var output: AsyncStream<HeardPhrase>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var interruptionTask: Task<Void, Never>?

    /// `expected`: words the recogniser should lean towards.
    init(expecting expected: [String] = VoiceVocabulary.of(.current).examples) { self.expected = expected }

    /// A flag the audio thread can read.
    private final class MuteSwitch: Sendable {
        private let value = Mutex(false)
        var isOn: Bool { value.withLock { $0 } }
        func set(_ on: Bool) { value.withLock { $0 = on } }
    }

    func start() async throws(VoiceProblem) -> AsyncStream<HeardPhrase> {
        guard await AVAudioApplication.requestRecordPermission() else { throw .microphoneOff }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: VoiceLanguage.current.localeCode())) else { throw .unsupported }
        let transcriber = DictationTranscriber(
            locale: locale,
            contentHints: [.shortForm, .farField],
            transcriptionOptions: [.punctuation],
            reportingOptions: [.volatileResults, .frequentFinalization],
            attributeOptions: []
        )
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
            try audio.setActive(true)

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            let hints = AnalysisContext()
            hints.contextualStrings = [.general: expected]
            try await analyzer.setContext(hints)
            let converter = try await AnalyzerInputConverter.converter(compatibleWith: [transcriber])
            let (inputs, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
            try await analyzer.start(inputSequence: inputs)
            self.analyzer = analyzer
            self.input = input

            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceProblem.unsupported }
            node.removeTap(onBus: 0)
            node.installTap(onBus: 0, bufferSize: 4096, format: format, block: Self.tap(converter: converter, muted: muted, into: input))
            engine.prepare()
            try engine.start()
        } catch {
            stop()
            throw error as? VoiceProblem ?? .failed
        }

        let (stream, output) = AsyncStream.makeStream(of: HeardPhrase.self)
        self.output = output
        resultsTask = Task {
            do {
                for try await result in transcriber.results {
                    output.yield(HeardPhrase(
                        text: String(result.text.characters),
                        start: result.range.start.seconds, end: result.range.end.seconds, isFinal: result.isFinal
                    ))
                }
            } catch {}
            output.finish()
        }
        // Siri or a call takes the microphone; carry on afterwards.
        interruptionTask = Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification) {
                let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue
                guard let self else { return }
                if ended {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    try? engine.start()
                }
            }
        }
        return stream
    }

    func setMuted(_ muted: Bool) { self.muted.set(muted) }

    func stop() {
        interruptionTask?.cancel()
        resultsTask?.cancel()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        input?.finish()
        output?.finish()
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
        analyzer = nil
        input = nil
        output = nil
        muted.set(false)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Built outside the main actor because it runs on the audio thread. While muted,
    /// silence goes in instead of sound, so the recogniser's clock keeps running.
    private nonisolated static func tap(
        converter: AnalyzerInputConverter, muted: MuteSwitch, into input: AsyncStream<AnalyzerInput>.Continuation
    ) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let converter = converter // Used only from the audio thread.
        return { buffer, time in
            if muted.isOn {
                for channel in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
                    if let data = channel.mData { memset(data, 0, Int(channel.mDataByteSize)) }
                }
            }
            for item in (try? converter.convert(buffer, at: nil)) ?? [] { input.yield(item) }
        }
    }
}

extension HandsFreeModel {
    /// The real voice and microphone, or silent fakes in tests of the screens.
    static func forApp() -> HandsFreeModel {
        if UITestMode.isOn {
            let defaults = UserDefaults(suiteName: "uitest") ?? .standard
            defaults.removeObject(forKey: defaultsKey) // Off at the start of every test.
            return HandsFreeModel(speaker: RecordingSpeaker(), listener: ScriptedListener(), defaults: defaults)
        }
        return HandsFreeModel(speaker: SystemSpeaker(), listener: DeviceVoiceListener())
    }
}
