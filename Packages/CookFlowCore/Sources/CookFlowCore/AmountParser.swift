import Foundation

/// Reads an amount the way cooks type it: "600 g", "1½ tbsp", "1 1/2 cups", "2", "pinch".
public enum AmountParser {
    public struct Amount: Sendable, Hashable {
        public var quantity: Double
        public var unit: String?

        public init(quantity: Double, unit: String?) {
            self.quantity = quantity
            self.unit = unit
        }
    }

    private static let glyphs: [Character: Double] = ["¼": 0.25, "½": 0.5, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "⅛": 0.125]

    public static func parse(_ text: String) -> Amount {
        var tokens = text.replacingOccurrences(of: ",", with: ".")
            .split(whereSeparator: \.isWhitespace).map(String.init)
        var quantity = 0.0
        var sawNumber = false
        while let token = tokens.first, let value = number(token) {
            quantity += value
            sawNumber = true
            tokens.removeFirst()
        }
        // A number glued to its unit: "600g".
        if !sawNumber, let first = tokens.first, let split = splitGlued(first) {
            quantity = split.0
            sawNumber = true
            tokens[0] = split.1
        }
        let unit = tokens.joined(separator: " ")
        return Amount(quantity: sawNumber ? quantity : 0, unit: unit.isEmpty ? nil : unit)
    }

    /// "2", "1.5", "1/2", "½", "1½".
    private static func number(_ token: String) -> Double? {
        if let value = Double(token) { return value }
        if let last = token.last, let glyph = glyphs[last] {
            let head = token.dropLast()
            if head.isEmpty { return glyph }
            if let whole = Double(head) { return whole + glyph }
        }
        let parts = token.split(separator: "/")
        if parts.count == 2, let top = Double(parts[0]), let bottom = Double(parts[1]), bottom != 0 { return top / bottom }
        return nil
    }

    private static func splitGlued(_ token: String) -> (Double, String)? {
        guard let index = token.firstIndex(where: { $0.isLetter }), index != token.startIndex,
              let value = number(String(token[..<index])) else { return nil }
        return (value, String(token[index...]))
    }
}
