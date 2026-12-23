import Foundation

/// Turns an ingredient amount, scaled for servings, into what a cook reads:
/// "600 g", "1½ tbsp", "3 cloves".
public enum AmountFormatter {
    /// Units shown as rounded decimals; everything else uses kitchen fractions.
    static let metricUnits: Set<String> = ["g", "kg", "mg", "ml", "l", "cl", "dl"]
    /// Units that read as words and take a plural "s".
    static let countUnits: Set<String> = ["clove", "slice", "piece", "cup", "can", "stalk", "sprig", "leaf", "head", "bunch", "pinch"]

    public static func format(quantity: Double, unit: String?, scale: Double) -> String {
        let value = quantity * scale
        let unitText = unit?.trimmingCharacters(in: .whitespaces) ?? ""
        guard value > 0 else { return unitText }
        if metricUnits.contains(unitText.lowercased()) {
            return "\(metric(value)) \(unitText)"
        }
        let number = fraction(value)
        guard !unitText.isEmpty else { return number }
        let plural = countUnits.contains(unitText.lowercased()) && value > 1.001
        return "\(number) \(unitText)\(plural ? pluralSuffix(unitText) : "")"
    }

    private static func metric(_ value: Double) -> String {
        if value >= 10 { return String(Int(value.rounded())) }
        let rounded = max((value * 10).rounded() / 10, 0.1)
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
    }

    /// Nearest quarter or third, never below ¼.
    private static func fraction(_ value: Double) -> String {
        let parts: [(Double, String)] = [(0, ""), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾"), (1, "")]
        var whole = Int(value)
        let rest = value - Double(whole)
        let nearest = parts.min { abs($0.0 - rest) < abs($1.0 - rest) } ?? (0, "")
        var glyph = nearest.1
        if nearest.0 == 1 { whole += 1; glyph = "" }
        if whole == 0 && glyph.isEmpty { glyph = "¼" }
        return whole == 0 ? glyph : "\(whole)\(glyph)"
    }

    private static func pluralSuffix(_ unit: String) -> String {
        switch unit.lowercased() {
        case "leaf": return "" // "leaves" would need a rewrite; keep it simple
        case "bunch", "pinch": return "es"
        default: return "s"
        }
    }
}

// String(localized:) looks in the app's own string catalog, App/Localizable.xcstrings.
extension EquipmentKind {
    /// Lower-case name for running text ("8 min · hands-on · burner").
    public var displayName: String {
        switch self {
        case .burner: String(localized: "burner")
        case .oven: String(localized: "oven")
        case .riceCooker: String(localized: "rice cooker")
        case .steamer: String(localized: "steamer")
        case .wok: String(localized: "wok")
        case .microwave: String(localized: "microwave")
        }
    }
}
