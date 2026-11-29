import CookFlowCore
import Foundation
import Testing
@testable import Scheduler

func placed(_ plan: Plan, _ s: SchedulerStep) throws -> ScheduledStep {
    try #require(plan.steps.first { $0.stepID == s.id })
}

func overlaps(_ a: (Date, Date), _ b: (Date, Date)) -> Bool {
    a.0 < b.1 && b.0 < a.1
}

/// The resource rules every plan must obey:
/// dependencies first, one cook's hands, one step per equipment unit at a time.
/// `stretched` steps may run longer than planned (overdue); `unordered` steps were
/// done out of order by the cook, so their dependencies are not checked.
func expectValid(
    _ plan: Plan, _ steps: [SchedulerStep], _ kitchen: Kitchen,
    stretched: Set<UUID> = [], unordered: Set<UUID> = []
) throws {
    #expect(plan.steps.count == steps.count)
    let byID = Dictionary(uniqueKeysWithValues: try steps.map { ($0.id, ($0, try placed(plan, $0))) })

    for (s, p) in byID.values {
        if !stretched.contains(s.id) {
            #expect(p.end.timeIntervalSince(p.start) == TimeInterval(s.durationMin * 60))
        }
        for dep in s.dependsOn where !unordered.contains(s.id) {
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
            let hands1 = (p1.start, p1.start.addingTimeInterval(TimeInterval(s1.activeMin * 60)))
            let hands2 = (p2.start, p2.start.addingTimeInterval(TimeInterval(s2.activeMin * 60)))
            if s1.activeMin > 0, s2.activeMin > 0 {
                #expect(!overlaps(hands1, hands2), "cook's hands double-booked")
            }
            if let k = s1.equipment, k == s2.equipment, p1.equipmentUnit == p2.equipmentUnit {
                #expect(!overlaps((p1.start, p1.end), (p2.start, p2.end)), "\(k) unit double-booked")
            }
        }
    }
}
