import Foundation

/// What a dish shows as its cover image.
public enum RecipeCover: Sendable, Hashable {
    case photo(Data)
    case emoji(String)

    /// Used when a recipe has no emoji of its own.
    public static let fallbackEmoji = "🍲"

    /// The cover rule from the spec: the photo the user chose as cover, else the latest
    /// photo from cooking it, else the photo it was captured from, else its emoji.
    /// Empty data counts as no photo; a blank emoji falls back to `fallbackEmoji`.
    public static func resolve(chosen: Data?, latestCook: Data?, capture: Data?, emoji: String) -> RecipeCover {
        if let photo = [chosen, latestCook, capture].lazy.compactMap({ $0 }).first(where: { !$0.isEmpty }) {
            return .photo(photo)
        }
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return .emoji(trimmed.isEmpty ? fallbackEmoji : trimmed)
    }
}
