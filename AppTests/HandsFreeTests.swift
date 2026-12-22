import Foundation
import Testing
@testable import CookFlow

@Suite("Voice commands")
struct CookingCommandTests {
    @Test("phrases become commands", arguments: [
        ("I'm done", CookingCommand.done), ("I’m done.", .done), ("Okay, done!", .done), ("Hey CookFlow, I'm done now", .done),
        ("What's next?", .whatsNext), ("what is the next step", .whatsNext), ("Next step.", .whatsNext),
        ("Say that again", .repeatStep), ("How much time is left?", .timeLeft), ("Pause the timer", .pause), ("Resume", .resume),
        ("Add five minutes", .addMinutes(5)), ("add 5 minutes please", .addMinutes(5)), ("Give me two more minutes", .addMinutes(2)),
        ("Add a minute", .addMinutes(1)), ("Another ten minutes", .addMinutes(10)), ("Stop listening", .stopListening),
        ("The rice smells good. I'm done.", .done),
    ])
    func understood(heard: String, command: CookingCommand) {
        #expect(CookingCommand.parse(heard) == command)
    }

    @Test("kitchen talk does nothing", arguments: [
        "", "Are you done with that?", "I'm not done", "dinner is almost done", "what's next week looking like", "it takes five minutes",
        "add salt", "add some more garlic", "we have five more minutes until the bus", "pause the movie", "add five hundred minutes",
    ])
    func ignored(heard: String) {
        #expect(CookingCommand.parse(heard) == nil)
    }
}

@MainActor
@Suite("Hands-free mode")
struct HandsFreeTests {
    let speaker = RecordingSpeaker()
    let listener = ScriptedListener()
    let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard

    final class Log { var commands: [CookingCommand] = [] }

    private func make(_ log: Log, reply: String? = nil) -> HandsFreeModel {
        let model = HandsFreeModel(speaker: speaker, listener: listener, defaults: defaults, settle: .milliseconds(30))
        model.onCommand = { log.commands.append($0); return reply }
        return model
    }

    private func phrase(_ text: String, _ start: Double, _ end: Double, final: Bool = true) -> HeardPhrase {
        HeardPhrase(text: text, start: start, end: end, isFinal: final)
    }

    @Test("a command is carried out once, though its words arrive several times")
    func once() async throws {
        let log = Log(), model = make(log)
        await model.turnOn()
        model.hear(phrase("I'm", 1, 1.2, final: false))
        model.hear(phrase("I'm done", 1, 1.6, final: false))
        for _ in 0..<500 where log.commands.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(log.commands == [.done])
        model.hear(phrase("I'm done.", 1, 1.6))
        #expect(log.commands == [.done])
        model.hear(phrase("I'm done.", 4, 4.6))
        #expect(log.commands == [.done, .done])
        #expect(model.lastHeard == "I'm done.")
    }

    @Test("words still changing don't count: \"I'm done\" growing into a longer sentence")
    func waits() async throws {
        let log = Log(), model = make(log)
        await model.turnOn()
        model.hear(phrase("I'm done", 1, 1.6, final: false))
        model.hear(phrase("I'm done with work at six", 1, 2.8, final: false))
        try await Task.sleep(for: .milliseconds(150))
        #expect(log.commands.isEmpty)
    }

    @Test("it doesn't act on its own voice")
    func ownVoice() async {
        let log = Log(), model = make(log)
        await model.turnOn()
        model.say("Say, I'm done, when you're ready.")
        #expect(listener.isMuted)
        #expect(model.state == .speaking)
        model.hear(phrase("I'm done", 1, 2))
        await model.finishSpeaking()
        #expect(!listener.isMuted)
        #expect(model.state == .listening)
        model.hear(phrase("I'm done", 1, 2))
        #expect(log.commands.isEmpty)
        model.hear(phrase("I'm done", 3, 4))
        #expect(log.commands == [.done])
    }

    @Test("the reply is read aloud, in order")
    func replies() async {
        let model = make(Log(), reply: "Added 5 minutes.")
        await model.turnOn()
        model.say("First.")
        await model.finishSpeaking()
        model.hear(phrase("add five minutes", 1, 2))
        await model.finishSpeaking()
        #expect(speaker.spoken == ["First.", "Added 5 minutes."])
    }

    @Test("without the microphone it still reads steps aloud and says why")
    func noMicrophone() async {
        listener.problem = .microphoneOff
        let model = make(Log())
        await model.turnOn()
        #expect(model.state == .speakOnly(.microphoneOff))
        model.say("Sear the pork.")
        await model.finishSpeaking()
        #expect(speaker.spoken == ["Sear the pork."])
        #expect(model.state == .speakOnly(.microphoneOff))
    }

    @Test("\"stop listening\" turns it off and is remembered; leaving the app is not")
    func remembers() async {
        let model = make(Log())
        await model.turnOn()
        model.suspend()
        #expect(!model.isOn && model.wasOn && !listener.isRunning)
        await model.turnOn()
        model.hear(phrase("stop listening", 1, 2))
        #expect(!model.isOn && !model.wasOn)
    }
}
