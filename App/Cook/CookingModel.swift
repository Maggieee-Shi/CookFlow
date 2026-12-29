import CookFlowCore
import Foundation
import Observation
import SwiftData

/// One step as cooking mode shows it.
struct CookingStep: Identifiable, Equatable {
    let id: UUID
    let text: String
    let dishTitle: String
    let dishEmoji: String
    let equipment: EquipmentKind?
    let equipmentUnit: Int?
    let plannedStart: Date
    let plannedEnd: Date
    let durationMin: Int
    let activeMin: Int
    /// What to see, hear or measure when it's done; empty if the recipe doesn't say.
    var doneWhen = ""
    var why = ""

    /// "Burner 1", "Rice cooker"; nil when no equipment.
    var equipmentLabel: String? {
        guard let equipment else { return nil }
        let name = equipment.displayName.prefix(1).uppercased() + equipment.displayName.dropFirst()
        return equipmentUnit.map { "\(name) \($0 + 1)" } ?? name
    }

    var isHandsOff: Bool { activeMin < durationMin }
}

/// Where a cook session is right now: worked out from its saved plan and progress.
///
/// Progress uses `StepProgress` only: a started step without `finishedAt` is the
/// one in front of the cook; a step whose `finishedAt` is still in the future is
/// running by itself (simmering, in the rice cooker); a past `finishedAt` is done.
struct CookingSnapshot: Equatable {
    struct Running: Equatable {
        let step: CookingStep
        let endsAt: Date
        /// How long the step takes in all, with any change the cook made.
        let total: TimeInterval
    }

    let steps: [CookingStep]
    let current: CookingStep?
    let currentStartedAt: Date?
    let running: [Running]
    let upNext: [CookingStep]
    /// One flag per step, in plan order: started or done.
    let progress: [Bool]
    /// When dinner will be ready on the current (re-planned) timeline.
    let serveAt: Date?
    /// How much later than the cook started out with dinner will be ready, in whole minutes.
    let minutesBehind: Int

    var isFinished: Bool { !steps.isEmpty && current == nil && running.isEmpty && upNext.isEmpty }

    /// `originalServeAt` is the serve time the cook started out with; without it the
    /// status reads "On time".
    @MainActor
    init(session: CookSession, now: Date, originalServeAt: Date? = nil) {
        let byID = Dictionary(
            (session.recipes ?? []).flatMap { recipe in recipe.orderedSteps.map { ($0.id, ($0, recipe)) } },
            uniquingKeysWith: { first, _ in first }
        )
        var notes: [UUID: String] = [:]
        for recipe in session.recipes ?? [] { notes.merge(SwapNotes.byStep(recipe, session: session)) { first, _ in first } }
        let progress = Dictionary(session.progress.map { ($0.stepID, $0) }, uniquingKeysWith: { _, last in last })
        let steps = session.plan.sorted { ($0.start, $0.end) < ($1.start, $1.end) }.compactMap { planned -> CookingStep? in
            guard let (step, recipe) = byID[planned.stepID] else { return nil }
            let time = StepTime(step, adjustedBy: progress[step.id]?.adjustedMinutes ?? 0)
            return CookingStep(
                id: step.id, text: [step.isAhead && !step.quickText.isEmpty ? step.quickText : step.text, notes[step.id] ?? ""].filter { !$0.isEmpty }.joined(separator: " "), dishTitle: recipe.title, dishEmoji: recipe.emoji,
                equipment: step.equipment, equipmentUnit: planned.equipmentUnit,
                plannedStart: planned.start, plannedEnd: planned.end,
                durationMin: time.durationMin, activeMin: time.activeMin,
                doneWhen: step.doneWhen, why: step.why
            )
        }
        let current = steps.first { progress[$0.id]?.startedAt != nil && progress[$0.id]?.finishedAt == nil }
        self.steps = steps
        self.current = current
        currentStartedAt = current.flatMap { progress[$0.id]?.startedAt }
        running = steps.compactMap { step in
            guard let end = progress[step.id]?.finishedAt, end > now else { return nil }
            let started = progress[step.id]?.startedAt ?? end.addingTimeInterval(-TimeInterval(step.durationMin * 60))
            return Running(step: step, endsAt: end, total: max(1, end.timeIntervalSince(started)))
        }
        upNext = Array(steps.filter { progress[$0.id]?.startedAt == nil }.prefix(2))
        self.progress = steps.map { progress[$0.id]?.startedAt != nil }
        // Never earlier than anything still running in the background.
        let serveAt = (steps.map(\.plannedEnd) + running.map(\.endsAt)).max() ?? session.targetServeAt
        self.serveAt = serveAt
        if let serveAt, let originalServeAt {
            minutesBehind = max(0, Int((serveAt.timeIntervalSince(originalServeAt) / 60).rounded()))
        } else {
            minutesBehind = 0
        }
    }

    /// "On time · serve 7:00" or "8 min behind · serve 7:00".
    func statusText(formatter: (Date) -> String) -> String {
        let status = minutesBehind >= 2 ? String(localized: "\(minutesBehind) min behind") : String(localized: "On time")
        guard let serveAt else { return status }
        return String(localized: "\(status) · serve \(formatter(serveAt))")
    }
}

/// Moves a cook session forward: start, done/next, pause.
@MainActor
@Observable
final class CookingViewModel {
    /// The step timer's pause; saved in `pauseStore` so it survives the app being killed.
    private(set) var pausedAt: Date?
    private(set) var pausedSeconds: TimeInterval = 0
    /// Shows cooking outside the app (Live Activity, step-timer notifications).
    var alerts: (any CookingAlerts)?
    /// The latest outside update; each one waits for the one before, so they apply in order.
    private(set) var outsideTask: Task<Void, Never>?
    /// What was last sent outside, so unchanged state is not sent again.
    private var lastOutside: CookingOutside?
    private var hasEndedOutside = false
    /// Where the pause is kept between launches.
    var pauseStore = CookingPauseStore.standard
    /// Re-plans the rest of the meal whenever a step starts.
    var replanner = CookingReplanner()
    /// The serve time the cook started out with, worked out once per session.
    /// Not observed: it is filled in while the view reads it.
    @ObservationIgnored private var original: (sessionID: UUID, serveAt: Date)?

    var isPaused: Bool { pausedAt != nil }

    /// Puts back the pause saved for this session, after the app was killed.
    func restore(_ session: CookSession) {
        let saved = pauseStore.load(session.id)
        pausedAt = saved?.pausedAt
        pausedSeconds = saved?.pausedSeconds ?? 0
    }

    private func savePause(_ session: CookSession) {
        pauseStore.save(CookingPause(pausedAt: pausedAt, pausedSeconds: pausedSeconds), for: session.id)
    }

    /// Starts the first step if nothing has started yet, or the next one if a dish was
    /// added when every other step had already started.
    func begin(_ session: CookSession, context: ModelContext, now: Date = Date()) {
        let snapshot = CookingSnapshot(session: session, now: now)
        guard snapshot.current == nil, let first = snapshot.upNext.first else { return }
        session.status = .cooking
        session.markStarted(first.id, at: now)
        // Starting later (or earlier) than planned moves the rest of the meal with it.
        replanner.replan(session, kitchen: CookingReplanner.kitchen(in: context), now: now)
        try? context.save()
        if let alerts {
            enqueue { await alerts.requestPermission() }
        }
        syncOutside(session, now: now)
    }

    /// Brings the plan up to date when cooking mode opens again, after time away.
    func refresh(_ session: CookSession, context: ModelContext, now: Date = Date()) {
        guard session.status == .cooking else { return }
        let before = session.plan
        replanner.replan(session, kitchen: CookingReplanner.kitchen(in: context), now: now)
        if session.plan != before { try? context.save() }
    }

    /// Finishes the current step and starts the next. A step with hands-off time left
    /// keeps running in the background until its time is up. When nothing is left,
    /// the session is finished.
    ///
    /// `endingTimer` stops the current step for good instead of leaving its hands-off
    /// time running.
    func next(_ session: CookSession, context: ModelContext, endingTimer: Bool = false, now: Date = Date()) {
        undo = nil
        let snapshot = CookingSnapshot(session: session, now: now)
        if let current = snapshot.current, let started = snapshot.currentStartedAt {
            let plannedEnd = started.addingTimeInterval(TimeInterval(current.durationMin * 60) + pausedSeconds)
            session.markFinished(current.id, at: current.isHandsOff && !endingTimer ? max(now, plannedEnd) : now)
        }
        pausedAt = nil
        pausedSeconds = 0
        savePause(session)
        // Re-plan from what really happened, then start whichever step the new plan
        // puts first, and re-plan again so that step is fixed at its real start.
        let kitchen = CookingReplanner.kitchen(in: context)
        replanner.replan(session, kitchen: kitchen, now: now)
        if let next = CookingSnapshot(session: session, now: now).upNext.first {
            session.markStarted(next.id, at: now)
            replanner.replan(session, kitchen: kitchen, now: now)
        }
        finishIfDone(session, now: now)
        try? context.save()
        syncOutside(session, now: now)
    }

    // MARK: Changing timers

    /// A timer just ended by hand, and what it takes to bring it back.
    struct Undo: Equatable {
        let label: String
        fileprivate let progress: [StepProgress]
        fileprivate let plan: [PlannedStep]
        fileprivate let pause: CookingPause
    }

    /// Offered after "End now" until the next change.
    private(set) var undo: Undo?

    /// Adds minutes to the step in front of the cook or one running by itself, and
    /// re-plans the rest. Time can't be taken off past zero.
    func adjust(_ stepID: UUID, byMinutes minutes: Int, in session: CookSession, context: ModelContext, now: Date = Date()) {
        let snapshot = CookingSnapshot(session: session, now: now)
        var minutes = minutes
        if let running = snapshot.running.first(where: { $0.step.id == stepID }) {
            guard running.endsAt.addingTimeInterval(TimeInterval(minutes * 60)) > now else { return }
            session.markFinished(stepID, at: running.endsAt.addingTimeInterval(TimeInterval(minutes * 60)))
        } else if let current = snapshot.current, current.id == stepID {
            minutes = max(minutes, 1 - current.durationMin)
            if minutes < 0, let left = remaining(snapshot, now: now), left + TimeInterval(minutes * 60) <= 0 { return }
        } else {
            return
        }
        undo = nil
        session.adjust(stepID, byMinutes: minutes)
        replanAfterTimerChange(session, context: context, now: now)
    }

    /// Whether `minutes` can come off this step without going past zero.
    func canAdjust(_ stepID: UUID, byMinutes minutes: Int, snapshot: CookingSnapshot, now: Date) -> Bool {
        if minutes > 0 { return true }
        let left = snapshot.running.first { $0.step.id == stepID }.map { $0.endsAt.timeIntervalSince(now) }
            ?? (snapshot.current?.id == stepID ? remaining(snapshot, now: now) : nil)
        return (left ?? 0) + TimeInterval(minutes * 60) > 0
    }

    /// Ends a timer now. Ending the current step's moves on to the next step.
    func endNow(_ stepID: UUID, in session: CookSession, context: ModelContext, now: Date = Date()) {
        let snapshot = CookingSnapshot(session: session, now: now)
        let pause = CookingPause(pausedAt: pausedAt, pausedSeconds: pausedSeconds)
        let before = { (step: CookingStep) in
            Undo(label: step.equipmentLabel ?? step.dishTitle, progress: session.progress, plan: session.plan, pause: pause)
        }
        if let running = snapshot.running.first(where: { $0.step.id == stepID }) {
            undo = before(running.step)
            session.markFinished(stepID, at: now)
            finishIfDone(session, now: now)
            replanAfterTimerChange(session, context: context, now: now)
        } else if let current = snapshot.current, current.id == stepID {
            let saved = before(current)
            next(session, context: context, endingTimer: true, now: now)
            undo = saved
        }
    }

    func undoEnd(in session: CookSession, context: ModelContext, now: Date = Date()) {
        guard let undo else { return }
        self.undo = nil
        session.progress = undo.progress
        session.plan = undo.plan
        session.status = .cooking
        pausedAt = undo.pause.pausedAt
        pausedSeconds = undo.pause.pausedSeconds
        savePause(session)
        replanAfterTimerChange(session, context: context, now: now)
    }

    func dismissUndo() { undo = nil }

    private func replanAfterTimerChange(_ session: CookSession, context: ModelContext, now: Date) {
        replanner.replan(session, kitchen: CookingReplanner.kitchen(in: context), aimingFor: originalServeAt(session, context: context), now: now)
        try? context.save()
        syncOutside(session, now: now)
    }

    /// The serve time the cook started out with (asked for, or as first planned).
    func originalServeAt(_ session: CookSession, context: ModelContext) -> Date? {
        if let original, original.sessionID == session.id { return original.serveAt }
        guard let serveAt = replanner.originalServeAt(session, kitchen: CookingReplanner.kitchen(in: context)) else { return nil }
        original = (session.id, serveAt)
        return serveAt
    }

    /// Ends the meal before it's done: its timers stop and it stays out of the diary.
    func stop(_ session: CookSession, context: ModelContext, now: Date = Date()) {
        undo = nil
        pausedAt = nil
        pausedSeconds = 0
        _ = try? MidCook.stop([session], context: context, pauseStore: pauseStore)
        syncOutside(session, now: now)
    }

    /// Marks the session finished once every step is done and nothing is running.
    func finishIfDone(_ session: CookSession, now: Date = Date()) {
        if CookingSnapshot(session: session, now: now).isFinished, session.status == .cooking {
            session.status = .finished
        }
    }

    func togglePause(_ session: CookSession? = nil, now: Date = Date()) {
        if let pausedAt {
            pausedSeconds += now.timeIntervalSince(pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
        if let session {
            savePause(session)
            syncOutside(session, now: now)
        }
    }

    /// Forgets a pause when the step changed elsewhere (Siri's "next step").
    func clearPause(_ session: CookSession? = nil) {
        pausedAt = nil
        pausedSeconds = 0
        if let session { savePause(session) }
    }

    /// Brings the Live Activity and step alerts in line with the session: shows the
    /// current step while cooking, ends both once the meal is finished.
    func syncOutside(_ session: CookSession, now: Date = Date()) {
        guard let alerts else { return }
        let sessionID = session.id
        let snapshot = CookingSnapshot(session: session, now: now)
        if session.status == .cooking,
           let outside = CookingOutside.make(snapshot: snapshot, pausedAt: pausedAt, pausedSeconds: pausedSeconds, now: now) {
            guard outside != lastOutside else { return }
            lastOutside = outside
            hasEndedOutside = false
            enqueue { await alerts.show(outside, sessionID: sessionID) }
        } else if !hasEndedOutside, lastOutside != nil || session.status != .cooking {
            lastOutside = nil
            hasEndedOutside = true
            enqueue { await alerts.end(sessionID: sessionID) }
        }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = outsideTask
        outsideTask = Task {
            await previous?.value
            await work()
        }
    }

    /// Time left on the current step (negative when over), honouring pauses.
    func remaining(_ snapshot: CookingSnapshot, now: Date) -> TimeInterval? {
        guard let current = snapshot.current, let started = snapshot.currentStartedAt else { return nil }
        let clock = pausedAt ?? now
        let elapsed = clock.timeIntervalSince(started) - pausedSeconds
        return TimeInterval(current.durationMin * 60) - elapsed
    }

    /// "6:42", "-1:05".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(abs(seconds).rounded(.down))
        return "\(seconds < 0 ? "-" : "")\(total / 60):\(String(format: "%02d", total % 60))"
    }
}
