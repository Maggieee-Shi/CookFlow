import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

@Suite("Recipe cover")
struct RecipeCoverTests {
    let chosen = Data([1]), latest = Data([2]), capture = Data([3])

    @Test("the chosen cover photo wins over everything")
    func chosenWins() {
        #expect(RecipeCover.resolve(chosen: chosen, latestCook: latest, capture: capture, emoji: "🐷") == .photo(chosen))
    }

    @Test("without a chosen photo, the latest photo from cooking it is used")
    func latestCookNext() {
        #expect(RecipeCover.resolve(chosen: nil, latestCook: latest, capture: capture, emoji: "🐷") == .photo(latest))
    }

    @Test("then the photo the recipe was captured from")
    func captureNext() {
        #expect(RecipeCover.resolve(chosen: nil, latestCook: nil, capture: capture, emoji: "🐷") == .photo(capture))
    }

    @Test("with no photos at all, the dish emoji")
    func emojiLast() {
        #expect(RecipeCover.resolve(chosen: nil, latestCook: nil, capture: nil, emoji: "🐷") == .emoji("🐷"))
    }

    @Test("empty photo data counts as no photo")
    func emptyDataSkipped() {
        #expect(RecipeCover.resolve(chosen: Data(), latestCook: nil, capture: capture, emoji: "🐷") == .photo(capture))
    }

    @Test("a blank emoji falls back to a generic dish", arguments: ["", "  "])
    func blankEmoji(emoji: String) {
        #expect(RecipeCover.resolve(chosen: nil, latestCook: nil, capture: nil, emoji: emoji) == .emoji(RecipeCover.fallbackEmoji))
    }

    @MainActor
    @Test("a recipe's cover uses its capture photo, else its emoji")
    func recipeCover() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let recipe = Recipe(title: "Pork", emoji: "🐷")
        container.mainContext.insert(recipe)
        #expect(recipe.cover == .emoji("🐷"))
        recipe.photo = capture
        #expect(recipe.cover == .photo(capture))
    }

    @MainActor
    @Test("a recipe made without an emoji gets the generic dish")
    func defaultEmoji() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let recipe = Recipe(title: "Mystery stew")
        container.mainContext.insert(recipe)
        #expect(recipe.emoji == RecipeCover.fallbackEmoji)
        #expect(recipe.cover == .emoji(RecipeCover.fallbackEmoji))
    }
}
