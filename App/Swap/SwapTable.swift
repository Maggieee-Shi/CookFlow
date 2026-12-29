import CookFlowCore
import Foundation

/// How the dish changes with a swap.
enum SwapEffect: String, CaseIterable {
    case veryClose, sweeter, saltierThinner, saltier, sharper, milder, stronger, lessSavoury, noAlcohol, paler, lessGlossy, lessCaramel
    case noNumbing, lessAroma, cloudier, nuttier, cooksFaster, crunchier, smokier, lessRich, leaner, leanerFaster, hotter, chewier, lessSmoky, firmer, softer

    var text: String {
        switch self {
        case .veryClose: String(localized: "Very close")
        case .sweeter: String(localized: "Sweeter")
        case .saltierThinner: String(localized: "Saltier and thinner, so start with less")
        case .saltier: String(localized: "Saltier")
        case .sharper: String(localized: "Sharper, less fruity")
        case .milder: String(localized: "Milder")
        case .stronger: String(localized: "Stronger taste")
        case .lessSavoury: String(localized: "Less savoury")
        case .noAlcohol: String(localized: "Milder, no alcohol")
        case .paler: String(localized: "Lighter color")
        case .lessGlossy: String(localized: "Less glossy sauce")
        case .lessCaramel: String(localized: "Less caramel taste")
        case .noNumbing: String(localized: "Hot, but not numbing")
        case .lessAroma: String(localized: "Less aroma")
        case .cloudier: String(localized: "Cloudier sauce")
        case .nuttier: String(localized: "Nuttier")
        case .cooksFaster: String(localized: "Softer, cooks faster")
        case .crunchier: String(localized: "Crunchier")
        case .smokier: String(localized: "Smokier")
        case .lessRich: String(localized: "Less rich")
        case .leaner: String(localized: "Leaner, a little drier")
        case .leanerFaster: String(localized: "Leaner, cooks faster")
        case .hotter: String(localized: "Hotter, less smoky")
        case .chewier: String(localized: "Chewier")
        case .lessSmoky: String(localized: "Less smoky")
        case .firmer: String(localized: "Firmer, holds its shape")
        case .softer: String(localized: "Softer, breaks more easily")
        }
    }
}

/// Swaps cooks agree on, with amounts. Checked by hand, unlike the model's ideas.
struct SwapTable: Sendable {
    private struct Part: Sendable {
        let id: String
        let ratio: Double
        /// Used instead when the original is counted ("2 shallots").
        let countRatio: Double
        /// "0.125 tsp" for each piece.
        let unitPerPiece: String?
    }

    static let shared = SwapTable(text: BundledText.load("swaps"), vocabulary: .shared)

    private let rows: [String: [(parts: [Part], effect: SwapEffect)]]
    private let vocabulary: IngredientVocabulary
    /// Everything named in the table, for tests.
    let ids: Set<String>

    init(text: String, vocabulary: IngredientVocabulary) {
        var rows: [String: [(parts: [Part], effect: SwapEffect)]] = [:]
        var ids: Set<String> = []
        for fields in BundledText.rows(text) where fields.count == 3 {
            guard let effect = SwapEffect(rawValue: fields[2]) else { continue }
            let parts = fields[1].components(separatedBy: " + ").compactMap { part -> Part? in
                let words = part.split(separator: " ").map(String.init)
                guard words.count >= 2 else { return nil }
                if words[1].hasPrefix("=") {
                    let amount = AmountParser.parse(String(words[1].dropFirst()))
                    return Part(id: words[0], ratio: amount.quantity, countRatio: amount.quantity, unitPerPiece: amount.unit)
                }
                let ratio = Double(words[1]) ?? 1
                return Part(id: words[0], ratio: ratio, countRatio: words.count > 2 ? Double(words[2]) ?? ratio : ratio, unitPerPiece: nil)
            }
            rows[fields[0], default: []].append((parts, effect))
            ids.formUnion([fields[0]] + parts.map(\.id))
        }
        self.rows = rows
        self.ids = ids
        self.vocabulary = vocabulary
    }

    private static let pieces: Set<String> = ["", "clove", "cloves", "stalk", "stalks", "piece", "pieces", "瓣", "根", "片", "かけ", "쪽", "tép", "cây", "diente", "dientes", "gousse", "gousses", "zehe", "zehen", "spicchio", "spicchi", "dente", "dentes"]

    /// Named in the language the ingredient is written in.
    func swaps(for name: String, quantity: Double, unit: String?) -> [IngredientSwap] {
        guard let (entry, language) = vocabulary.find(name) else { return [] }
        let isCounted = Self.pieces.contains(unit?.lowercased() ?? "")
        return (rows[entry.id] ?? []).compactMap { row in
            // "Per piece" makes no sense for 50 g of garlic.
            if !isCounted, row.parts.contains(where: { $0.unitPerPiece != nil }) { return nil }
            let parts = row.parts.compactMap { part -> IngredientSwap.Part? in
                guard let other = vocabulary.entries[part.id] else { return nil }
                return IngredientSwap.Part(other.name(language), quantity * (isCounted ? part.countRatio : part.ratio), part.unitPerPiece ?? unit)
            }
            return IngredientSwap(parts: parts, effect: row.effect.text)
        }
    }

    /// Allergens the swap brings that the original doesn't have.
    func newAllergens(in swap: IngredientSwap, insteadOf name: String) -> [String] {
        let before = Set(vocabulary.find(name)?.entry.allergens ?? [])
        var seen = before
        return swap.parts.flatMap { vocabulary.find($0.name)?.entry.allergens ?? [] }.filter { seen.insert($0).inserted }
    }
}
