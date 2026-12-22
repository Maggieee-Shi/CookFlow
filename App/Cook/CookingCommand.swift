import CookFlowCore
import Foundation
import SwiftData

/// Everything the cook can ask for without touching the screen. Siri and hands-free
/// mode both turn into one of these, so a phrase always does the same thing.
enum CookingCommand: Equatable, Sendable {
    /// Finishes the current step and starts the next.
    case done
    /// Reads the step after this one, without moving on.
    case whatsNext
    case repeatStep
    case timeLeft
    case addMinutes(Int)
    case pause
    case resume
    case stopListening

    /// The command in something that was heard, or nil. The whole sentence has to be a
    /// command, so kitchen talk such as "are you done with that" does nothing.
    static func parse(_ heard: String) -> CookingCommand? {
        // Several sentences can arrive together; the last one counts.
        let sentences = heard.split(whereSeparator: { ".!?\n".contains($0) })
        guard let last = sentences.last(where: { !$0.allSatisfy(\.isWhitespace) }) else { return nil }
        let words = last.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") })
            .map(String.init)
            .filter { !fillers.contains($0) }
        let text = words.joined(separator: " ")
        if let command = phrases[text] { return command }
        return minutesToAdd(words)
    }

    /// Phrases to give the speech recogniser as hints.
    static let examples = ["I'm done", "what's next", "next step", "repeat that", "how long left", "add five minutes", "pause", "resume", "stop listening"]

    private static let fillers: Set<String> = ["ok", "okay", "hey", "siri", "cookflow", "please", "um", "uh", "so", "well", "now", "the", "alright"]

    private static let phrases: [String: CookingCommand] = {
        let groups: [(CookingCommand, [String])] = [
            (.done, ["done", "i'm done", "im done", "i am done", "all done", "done with this step", "i'm done with this step", "finished", "i'm finished",
                     "i am finished", "that's done", "it's done", "go to next step", "move on"]),
            (.whatsNext, ["next", "what's next", "whats next", "what is next", "next step", "what's next step", "what is next step", "what do i do next"]),
            (.repeatStep, ["repeat", "repeat that", "repeat step", "repeat this step", "say that again", "say it again", "again", "what was that",
                           "what do i do", "current step", "read step"]),
            (.timeLeft, ["how long", "how long left", "how much time", "how much time left", "how much time is left", "how much longer", "how long is left",
                         "time left", "how many minutes left"]),
            (.pause, ["pause", "pause timer", "wait", "hold on"]),
            (.resume, ["resume", "resume timer", "continue", "keep going", "start again"]),
            (.stopListening, ["stop listening", "stop hands free", "hands free off", "turn off hands free"]),
        ]
        return Dictionary(groups.flatMap { command, texts in texts.map { ($0, command) } }, uniquingKeysWith: { first, _ in first })
    }()

    /// "add five minutes", "5 more minutes", "give me two more minutes".
    private static func minutesToAdd(_ words: [String]) -> CookingCommand? {
        let asks: Set<String> = ["add", "more", "another", "extra", "give"]
        let rest: Set<String> = asks.union(["me", "minute", "minutes", "to", "timer", "this"])
        guard words.contains(where: asks.contains), words.contains(where: { $0.hasPrefix("minute") }) else { return nil }
        let others = words.filter { !rest.contains($0) }
        if others.isEmpty, words.contains("minute") { return .addMinutes(1) }
        guard others.count == 1, let number = Int(others[0]) ?? spokenNumbers[others[0]], (1...60).contains(number) else { return nil }
        return .addMinutes(number)
    }

    private static let spokenNumbers = [
        "a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "fifteen": 15, "twenty": 20, "thirty": 30,
    ]
}

/// Carries out commands and words the answer, spoken by Siri or by CookFlow.
@MainActor
enum CookingCommandRunner {
    static let nothingCooking = "Nothing is cooking right now. Open CookFlow and start cooking first."

    /// For Siri: finds tonight's meal first.
    static func run(_ command: CookingCommand, context: ModelContext, alerts: (any CookingAlerts)?,
                    pauseStore: CookingPauseStore = .standard, now: Date = Date()) async -> String {
        let sessions = (try? context.fetch(FetchDescriptor<CookSession>())) ?? []
        guard let session = Tonight.session(in: sessions, now: now), session.status == .cooking else { return nothingCooking }
        let model = CookingViewModel()
        model.pauseStore = pauseStore
        model.alerts = alerts
        model.restore(session)
        let reply = run(command, session: session, model: model, context: context, now: now)
        await model.outsideTask?.value
        return reply
    }

    static func run(_ command: CookingCommand, session: CookSession, model: CookingViewModel, context: ModelContext, now: Date = Date()) -> String {
        let snapshot = CookingSnapshot(session: session, now: now)
        switch command {
        case .done:
            model.next(session, context: context, now: now)
            return describeNow(CookingSnapshot(session: session, now: now), status: session.status)
        case .whatsNext:
            guard let next = snapshot.upNext.first else {
                return snapshot.current == nil ? describeNow(snapshot, status: session.status) : "This is the last step."
            }
            return "After this, \(next.dishTitle): \(next.text)"
        case .repeatStep:
            guard let current = snapshot.current else { return describeNow(snapshot, status: session.status) }
            return describe(current)
        case .timeLeft:
            return timeLeft(snapshot, model: model, now: now)
        case .addMinutes(let minutes):
            guard let target = snapshot.current ?? snapshot.running.min(by: { $0.endsAt < $1.endsAt })?.step else {
                return describeNow(snapshot, status: session.status)
            }
            model.adjust(target.id, byMinutes: minutes, in: session, context: context, now: now)
            return "Added \(count(minutes)) to \(target.dishTitle)."
        case .pause:
            guard snapshot.current != nil else { return "There's no step timer to pause." }
            if !model.isPaused { model.togglePause(session, now: now) }
            return "Paused."
        case .resume:
            if model.isPaused { model.togglePause(session, now: now) }
            return "Timer running."
        case .stopListening:
            return "Hands-free is off."
        }
    }

    /// "Red-braised pork belly: Sear the pork. 8 minutes."
    static func describe(_ step: CookingStep) -> String {
        let text = step.text.hasSuffix(".") ? step.text : step.text + "."
        return "\(step.dishTitle): \(text) \(count(step.durationMin))\(step.isHandsOff ? ", mostly hands-off" : "")."
    }

    static func describeNow(_ snapshot: CookingSnapshot, status: CookSessionStatus) -> String {
        if status == .finished || snapshot.isFinished { return "That was the last step. Dinner is served!" }
        if let current = snapshot.current { return "Next, \(describe(current))" }
        if let waiting = snapshot.running.min(by: { $0.endsAt < $1.endsAt }) {
            let time = waiting.endsAt.formatted(date: .omitted, time: .shortened)
            return "Every step is going. \(waiting.step.dishTitle) is done at \(time)."
        }
        return "That was the last step. Dinner is served!"
    }

    private static func timeLeft(_ snapshot: CookingSnapshot, model: CookingViewModel, now: Date) -> String {
        var parts: [String] = []
        if let current = snapshot.current, let left = model.remaining(snapshot, now: now) {
            parts.append(left > 0 ? "\(current.dishTitle): \(roughly(left)) left on this step." : "\(current.dishTitle): time is up on this step.")
        }
        parts += snapshot.running.sorted { $0.endsAt < $1.endsAt }.map {
            "\($0.step.equipmentLabel ?? $0.step.dishTitle): \(roughly($0.endsAt.timeIntervalSince(now)))."
        }
        return parts.isEmpty ? "No timers are running." : parts.joined(separator: " ")
    }

    private static func roughly(_ seconds: TimeInterval) -> String {
        seconds < 60 ? "less than a minute" : count(Int((seconds / 60).rounded()))
    }

    private static func count(_ minutes: Int) -> String { minutes == 1 ? "1 minute" : "\(minutes) minutes" }
}
