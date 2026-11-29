import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
private let serveAt = now.addingTimeInterval(3 * 3600)

private func minutes(_ m: Int) -> TimeInterval { TimeInterval(m * 60) }

private func step(
    _ dish: UUID,
    duration: Int,
    active: Int = 0,
    equipment: EquipmentKind? = nil,
    dependsOn: [SchedulerStep] = [],
    canHold: Int = 0
) -> SchedulerStep {
    SchedulerStep(
        id: UUID(), dishID: dish, durationMin: duration, activeMin: active,
        equipment: equipment, dependsOn: dependsOn.map(\.id), canHoldMin: canHold
    )
}

private func placed(_ plan: Plan, _ s: SchedulerStep) throws -> ScheduledStep {
    try #require(plan.steps.first { $0.stepID == s.id })
}

private func overlaps(_ a: (Date, Date), _ b: (Date, Date)) -> Bool {
    a.0 < b.1 && b.0 < a.1
}

/// The resource rules every plan must obey:
/// dependencies first, one cook's hands, one step per equipment unit at a time.
private func expectValid(_ plan: Plan, _ steps: [SchedulerStep], _ kitchen: Kitchen) throws {
    #expect(plan.steps.count == steps.count)
    let byID = Dictionary(uniqueKeysWithValues: try steps.map { ($0.id, ($0, try placed(plan, $0))) })

    for (s, p) in byID.values {
        #expect(p.end.timeIntervalSince(p.start) == minutes(s.durationMin))
        for dep in s.dependsOn {
            #expect(try #require(byID[dep]).1.end <= p.start, "dependency ends after its dependent starts")
        }
        if let kind = s.equipment {
            let unit = try #require(p.equipmentUnit)
            #expect((0..<kitchen.count(of: kind)).contains(unit))
        } else {
            #expect(p.equipmentUnit == nil)
        }
    }

    let pairs = Array(byID.values)
    for i in pairs.indices {
        for j in pairs.indices where j > i {
            let (s1, p1) = pairs[i], (s2, p2) = pairs[j]
            let hands1 = (p1.start, p1.start.addingTimeInterval(minutes(s1.activeMin)))
            let hands2 = (p2.start, p2.start.addingTimeInterval(minutes(s2.activeMin)))
            if s1.activeMin > 0, s2.activeMin > 0 {
                #expect(!overlaps(hands1, hands2), "cook's hands double-booked")
            }
            if let k = s1.equipment, k == s2.equipment, p1.equipmentUnit == p2.equipmentUnit {
                #expect(!overlaps((p1.start, p1.end), (p2.start, p2.end)), "\(k) unit double-booked")
            }
        }
    }
}

@Suite("Planning: several dishes with hands and equipment")
struct MultiDishPlanTests {
    let scheduler = CookScheduler()

    // (a)
    @Test("two dishes sharing one burner never overlap on it")
    func oneBurnerNoOverlap() throws {
        let soup = step(UUID(), duration: 30, equipment: .burner, canHold: 30)
        let sauce = step(UUID(), duration: 20, equipment: .burner, canHold: 30)
        let kitchen = Kitchen(equipment: [.burner: 1])

        let plan = try scheduler.plan(steps: [soup, sauce], kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, [soup, sauce], kitchen)
        #expect(try placed(plan, soup).equipmentUnit == 0)
        #expect(try placed(plan, sauce).equipmentUnit == 0)
        // One of them ends at serveAt; the other ends exactly when it starts.
        let ends = try [placed(plan, soup).end, placed(plan, sauce).end].sorted()
        let starts = try [placed(plan, soup).start, placed(plan, sauce).start].sorted()
        #expect(ends[1] == serveAt)
        #expect(ends[0] == starts[1])
    }

    @Test("with two burners the same dishes cook side by side on different units")
    func twoBurnersInParallel() throws {
        let soup = step(UUID(), duration: 30, equipment: .burner)
        let sauce = step(UUID(), duration: 20, equipment: .burner)
        let kitchen = Kitchen(equipment: [.burner: 2])

        let plan = try scheduler.plan(steps: [soup, sauce], kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, [soup, sauce], kitchen)
        #expect(try placed(plan, soup).end == serveAt)
        #expect(try placed(plan, sauce).end == serveAt)
        #expect(try Set([placed(plan, soup).equipmentUnit, placed(plan, sauce).equipmentUnit]) == [0, 1])
    }

    // (b)
    @Test("hands-on time of two dishes never overlaps")
    func handsNeverOverlap() throws {
        let chopA = step(UUID(), duration: 10, active: 10)
        let chopB = step(UUID(), duration: 15, active: 15)

        let plan = try scheduler.plan(steps: [chopA, chopB], kitchen: Kitchen(equipment: [:]), serveAt: serveAt, now: now)

        try expectValid(plan, [chopA, chopB], Kitchen(equipment: [:]))
        let a = try placed(plan, chopA), b = try placed(plan, chopB)
        #expect(!overlaps((a.start, a.end), (b.start, b.end)))
        #expect(max(a.end, b.end) == serveAt)
    }

    @Test("hands-on time sits at the start of a step; its hands-off tail frees the cook")
    func handsOnAtStart() throws {
        // Start rice: 5 min hands-on, then 35 min in the rice cooker without the cook.
        let rice = step(UUID(), duration: 40, active: 5, equipment: .riceCooker)
        let slice = step(UUID(), duration: 10, active: 10)
        let kitchen = Kitchen(equipment: [.riceCooker: 1])

        let plan = try scheduler.plan(steps: [rice, slice], kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, [rice, slice], kitchen)
        #expect(try placed(plan, rice).end == serveAt)
        #expect(try placed(plan, slice).end == serveAt)
    }

    @Test("when hands clash, the pushed-back step drags its dependencies earlier too")
    func handsClashPushesDependencies() throws {
        let dishA = UUID(), dishB = UUID()
        let wash = step(dishA, duration: 5, active: 5)
        let peel = step(dishA, duration: 10, active: 10, dependsOn: [wash], canHold: 30)
        let plate = step(dishB, duration: 10, active: 10, canHold: 0)
        let steps = [wash, peel, plate]
        let kitchen = Kitchen(equipment: [:])

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, steps, kitchen)
        #expect(try placed(plan, plate).end == serveAt)  // can't wait, gets the last slot
        #expect(try placed(plan, peel).end == serveAt.addingTimeInterval(-minutes(10)))
        #expect(try placed(plan, wash).end == placed(plan, peel).start)
    }

    // (c)
    @Test("a hands-off simmer lets another dish's prep run at the same time")
    func simmerFreesTheCook() throws {
        let simmer = step(UUID(), duration: 30, active: 0, equipment: .burner)
        let prep = step(UUID(), duration: 15, active: 15)
        let kitchen = Kitchen(equipment: [.burner: 1])

        let plan = try scheduler.plan(steps: [simmer, prep], kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, [simmer, prep], kitchen)
        let s = try placed(plan, simmer), p = try placed(plan, prep)
        #expect(s.end == serveAt)
        #expect(p.end == serveAt)
        #expect(overlaps((s.start, s.end), (p.start, p.end)))
    }

    @Test(
        "the dish that cannot wait gets the last slot, whatever the input order",
        arguments: [false, true]
    )
    func lowHoldGetsLastSlot(reversed: Bool) throws {
        let braise = step(UUID(), duration: 30, equipment: .burner, canHold: 20)
        let fry = step(UUID(), duration: 6, active: 6, equipment: .burner, canHold: 2)
        let steps = reversed ? [fry, braise] : [braise, fry]
        let kitchen = Kitchen(equipment: [.burner: 1])

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, steps, kitchen)
        #expect(try placed(plan, fry).end == serveAt)
        #expect(try placed(plan, braise).end == serveAt.addingTimeInterval(-minutes(6)))
    }

    // (d)
    @Test("rice + braise + stir-fry with 2 burners and 1 rice cooker all land within their hold time")
    func riceBraiseStirFry() throws {
        let rice = UUID(), braise = UUID(), stirFry = UUID()

        let washRice = step(rice, duration: 5, active: 5)
        let cookRice = step(rice, duration: 40, active: 1, equipment: .riceCooker, dependsOn: [washRice], canHold: 15)

        let prepBraise = step(braise, duration: 15, active: 15)
        let sear = step(braise, duration: 8, active: 8, equipment: .burner, dependsOn: [prepBraise])
        let simmer = step(braise, duration: 45, active: 0, equipment: .burner, dependsOn: [sear], canHold: 20)

        let chopVeg = step(stirFry, duration: 10, active: 10)
        let makeSauce = step(stirFry, duration: 5, active: 5, equipment: .burner)
        let fry = step(stirFry, duration: 6, active: 6, equipment: .burner, dependsOn: [chopVeg, makeSauce], canHold: 2)

        let steps = [washRice, cookRice, prepBraise, sear, simmer, chopVeg, makeSauce, fry]
        let kitchen = Kitchen(equipment: [.burner: 2, .riceCooker: 1])

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, steps, kitchen)
        for last in [cookRice, simmer, fry] {
            let end = try placed(plan, last).end
            #expect(end <= serveAt)
            #expect(end >= serveAt.addingTimeInterval(-minutes(last.canHoldMin)), "dish finished too early")
        }
        #expect(plan.serveAt == serveAt)
        #expect(plan.startAt == plan.steps.map(\.start).min())
    }

    @Test("start-now planning with resources begins at now and serves at the last end")
    func startNowWithResources() throws {
        let a = step(UUID(), duration: 20, active: 20)
        let b = step(UUID(), duration: 10, active: 10)
        let kitchen = Kitchen(equipment: [:])

        let plan = try scheduler.plan(steps: [a, b], kitchen: kitchen, serveAt: nil, now: now)

        try expectValid(plan, [a, b], kitchen)
        #expect(plan.startAt == now)
        #expect(plan.serveAt == now.addingTimeInterval(minutes(30)))
        #expect(plan.steps.map(\.end).max() == plan.serveAt)
    }

    @Test("a busy kitchen: four dishes sharing hands and a single burner still obey every rule")
    func busyKitchen() throws {
        var steps: [SchedulerStep] = []
        for hold in [0, 5, 10, 30] {
            let dish = UUID()
            let prep = step(dish, duration: 10, active: 8)
            let cook = step(dish, duration: 12, active: 4, equipment: .burner, dependsOn: [prep])
            let finish = step(dish, duration: 3, active: 3, dependsOn: [cook], canHold: hold)
            steps += [prep, cook, finish]
        }
        let kitchen = Kitchen(equipment: [.burner: 1])

        let plan = try scheduler.plan(steps: steps, kitchen: kitchen, serveAt: serveAt, now: now)

        try expectValid(plan, steps, kitchen)
        #expect(plan.steps.map(\.end).max() == serveAt)
    }
}
