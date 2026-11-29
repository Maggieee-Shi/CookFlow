/// A kind of kitchen equipment a step can need. Counts per kind live in the
/// kitchen setup (onboarding); the scheduler treats each unit as a resource.
public enum EquipmentKind: String, Sendable, Hashable, Codable, CaseIterable {
    case burner
    case oven
    case riceCooker
    case steamer
    case wok
    case microwave
}
