import CookFlowCore
import Foundation

/// One recipe step as the scheduler sees it: timing, equipment and order only.
public struct SchedulerStep: Sendable, Hashable {
    public let id: UUID
    public let dishID: UUID
    /// Total time in minutes.
    public let durationMin: Int
    /// Hands-on time in minutes; `0...durationMin`. Hands-off time holds only the equipment.
    public let activeMin: Int
    public let equipment: EquipmentKind?
    public let dependsOn: [UUID]
    /// How long the result can wait before serving. Only meaningful for a dish's last step.
    public let canHoldMin: Int

    public init(
        id: UUID,
        dishID: UUID,
        durationMin: Int,
        activeMin: Int,
        equipment: EquipmentKind?,
        dependsOn: [UUID],
        canHoldMin: Int
    ) {
        self.id = id
        self.dishID = dishID
        self.durationMin = durationMin
        self.activeMin = activeMin
        self.equipment = equipment
        self.dependsOn = dependsOn
        self.canHoldMin = canHoldMin
    }
}

/// The equipment available, as a count per kind. A missing kind means none.
public struct Kitchen: Sendable, Hashable {
    public let equipment: [EquipmentKind: Int]

    public init(equipment: [EquipmentKind: Int]) {
        self.equipment = equipment
    }

    /// Number of units of `kind`, never negative.
    public func count(of kind: EquipmentKind) -> Int {
        max(equipment[kind] ?? 0, 0)
    }
}

/// A step placed in time.
public struct ScheduledStep: Sendable, Hashable {
    public let stepID: UUID
    public let start: Date
    public let end: Date
    /// Which unit of the step's equipment it uses (0-based), or nil if it needs none.
    public let equipmentUnit: Int?

    public init(stepID: UUID, start: Date, end: Date, equipmentUnit: Int?) {
        self.stepID = stepID
        self.start = start
        self.end = end
        self.equipmentUnit = equipmentUnit
    }
}

/// A full cooking timeline across every chosen dish.
public struct Plan: Sendable, Hashable {
    public let steps: [ScheduledStep]
    public let startAt: Date
    public let serveAt: Date

    public init(steps: [ScheduledStep], startAt: Date, serveAt: Date) {
        self.steps = steps
        self.startAt = startAt
        self.serveAt = serveAt
    }
}
