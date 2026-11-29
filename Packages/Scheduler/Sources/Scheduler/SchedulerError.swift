import CookFlowCore
import Foundation

/// Why a set of steps cannot be scheduled. Each case names the step(s) at fault
/// so the recipe editor can show the error next to the right step.
public enum SchedulerError: Error, Sendable, Hashable {
    /// Two or more steps share this id.
    case duplicateStep(UUID)
    /// `step` depends on `missing`, which is not in the step list.
    case missingDependency(step: UUID, missing: UUID)
    /// `durationMin <= 0`, `activeMin < 0`, `activeMin > durationMin` or `canHoldMin < 0`.
    case invalidDuration(step: UUID)
    /// `step` needs equipment the kitchen has none of.
    case impossibleEquipment(step: UUID, kind: EquipmentKind)
    /// These steps depend on each other in a loop, listed in input order.
    case cycle([UUID])

    /// The steps the editor should highlight for this error.
    public var stepIDs: [UUID] {
        switch self {
        case .duplicateStep(let id): [id]
        case .missingDependency(let step, _): [step]
        case .invalidDuration(let step): [step]
        case .impossibleEquipment(let step, _): [step]
        case .cycle(let ids): ids
        }
    }
}
