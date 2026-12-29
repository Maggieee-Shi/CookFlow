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
    /// Reads the reason for this step, and how to tell it's done.
    case why
    case timeLeft
    case addMinutes(Int)
    case pause
    case resume
    case stopListening

    /// The command in something that was heard, or nil. The whole sentence has to be a
    /// command, so kitchen talk such as "are you done with that" does nothing.
    static func parse(_ heard: String, language: VoiceLanguage = .current) -> CookingCommand? {
        VoiceVocabulary.of(language).command(in: heard)
    }
}

/// Carries out commands and words the answer, spoken by Siri or by CookFlow. The tone is
/// a friend in the kitchen: short sentences, one thing at a time.
@MainActor
enum CookingCommandRunner {
    static var nothingCooking: String { String(localized: "Nothing is cooking right now. Open CookFlow and start cooking first.") }
    /// Said when a step's own timer runs out.
    static var timeIsUp: String { String(localized: "Time's up on this one. Tell me “I'm done” when you're ready.") }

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
                return snapshot.current == nil ? describeNow(snapshot, status: session.status) : String(localized: "Nothing after this. You're on the last step!")
            }
            return String(localized: "After this comes \(next.dishTitle). \(sentence(next.text))")
        case .repeatStep:
            guard let current = snapshot.current else { return describeNow(snapshot, status: session.status) }
            return describe(current)
        case .why:
            guard let current = snapshot.current else { return describeNow(snapshot, status: session.status) }
            return reason(current)
        case .timeLeft:
            return timeLeft(snapshot, model: model, now: now)
        case .addMinutes(let minutes):
            guard let target = snapshot.current ?? snapshot.running.min(by: { $0.endsAt < $1.endsAt })?.step else {
                return describeNow(snapshot, status: session.status)
            }
            model.adjust(target.id, byMinutes: minutes, in: session, context: context, now: now)
            return String(localized: "Sure, \(count(minutes)) more for \(target.dishTitle).")
        case .pause:
            guard snapshot.current != nil else { return String(localized: "There's no timer to pause right now.") }
            if !model.isPaused { model.togglePause(session, now: now) }
            return String(localized: "Okay, paused. Take your time.")
        case .resume:
            if model.isPaused { model.togglePause(session, now: now) }
            return String(localized: "Okay, the timer is going again.")
        case .stopListening:
            return String(localized: "Hands-free is off.")
        }
    }

    /// "Because a wet surface steams. It's done when it feels dry."
    static func reason(_ step: CookingStep) -> String {
        var parts: [String] = []
        if !step.why.isEmpty { parts.append(String(localized: "Here's why: \(sentence(step.why))")) }
        if !step.doneWhen.isEmpty { parts.append(String(localized: "You're done when: \(sentence(step.doneWhen))")) }
        return parts.isEmpty ? String(localized: "The recipe doesn't give a reason for this step.") : parts.joined(separator: " ")
    }

    /// "Red-braised pork belly. Sear the pork. That's about 8 minutes."
    static func describe(_ step: CookingStep) -> String {
        let time = count(step.durationMin)
        return step.isHandsOff
            ? String(localized: "\(step.dishTitle). \(sentence(step.text)) That takes about \(time), mostly on its own.")
            : String(localized: "\(step.dishTitle). \(sentence(step.text)) That's about \(time).")
    }

    /// For the step that has just started: "Nice! Next up: Red-braised pork belly. …"
    static func describeNext(_ step: CookingStep) -> String {
        String(localized: "Nice! Next up: \(describe(step))")
    }

    /// A background timer has run out: "Rice cooker is done. Check on Steamed rice."
    static func finished(_ step: CookingStep) -> String {
        guard let equipment = step.equipmentLabel else { return String(localized: "\(step.dishTitle) is ready. Go and take a look.") }
        return String(localized: "\(equipment) is done. Go and check on \(step.dishTitle).")
    }

    static func describeNow(_ snapshot: CookingSnapshot, status: CookSessionStatus) -> String {
        let served = String(localized: "That was the last step. Dinner is served. Enjoy!")
        if status == .finished || snapshot.isFinished { return served }
        if let current = snapshot.current { return describeNext(current) }
        if let waiting = snapshot.running.min(by: { $0.endsAt < $1.endsAt }) {
            let time = waiting.endsAt.formatted(date: .omitted, time: .shortened)
            return String(localized: "Everything is going, so take a breather. \(waiting.step.dishTitle) is done at \(time).")
        }
        return served
    }

    private static func timeLeft(_ snapshot: CookingSnapshot, model: CookingViewModel, now: Date) -> String {
        var parts: [String] = []
        if let current = snapshot.current, let left = model.remaining(snapshot, now: now) {
            parts.append(left > 0 ? String(localized: "\(current.dishTitle) has \(roughly(left)) left on this step.") : String(localized: "Time is up on this step of \(current.dishTitle)."))
        }
        parts += snapshot.running.sorted { $0.endsAt < $1.endsAt }.map {
            String(localized: "\($0.step.equipmentLabel ?? $0.step.dishTitle) has \(roughly($0.endsAt.timeIntervalSince(now))) to go.")
        }
        return parts.isEmpty ? String(localized: "No timers are running.") : parts.joined(separator: " ")
    }

    private static func roughly(_ seconds: TimeInterval) -> String {
        seconds < 60 ? String(localized: "less than a minute") : count(Int((seconds / 60).rounded()))
    }

    static func count(_ minutes: Int) -> String {
        minutes == 1 ? String(localized: "1 minute") : String(localized: "\(minutes) minutes")
    }

    /// The step's text, ending like a sentence so the voice pauses after it.
    private static func sentence(_ text: String) -> String {
        guard let last = text.last, !".!?。！？".contains(last) else { return text }
        return text + (VoiceLanguage.current.endsSentencesWithFullWidthStop ? "。" : ".")
    }
}
