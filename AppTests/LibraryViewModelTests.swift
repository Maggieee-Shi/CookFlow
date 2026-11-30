import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Library view model")
struct LibraryViewModelTests {
    let container: ModelContainer
    let recipes: [Recipe]
    let model = LibraryViewModel()

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        recipes = SampleData.insertRecipes(into: container.mainContext)
    }

    private func titles(_ content: LibraryViewModel.Content) -> [String] {
        if case .recipes(let items) = content { return items.map(\.title) }
        return []
    }

    @Test("no recipes at all shows the empty state")
    func empty() {
        #expect(model.content(for: []) == .empty)
    }

    @Test("with no search, every recipe shows in the given order")
    func allRecipes() {
        #expect(titles(model.content(for: recipes)) == recipes.map(\.title))
    }

    @Test("search matches titles, ignoring case")
    func searchTitle() {
        model.searchText = "PORK"
        #expect(titles(model.content(for: recipes)) == ["Red-braised pork belly"])
    }

    @Test("search matches ingredient names")
    func searchIngredient() {
        model.searchText = "garlic"
        #expect(titles(model.content(for: recipes)) == ["Garlic bok choy stir-fry"])
        model.searchText = "water"
        #expect(titles(model.content(for: recipes)) == ["Steamed jasmine rice"])
    }

    @Test("search ignores accents and surrounding spaces")
    func searchNormalised() {
        let crepe = Recipe(title: "Crêpes")
        container.mainContext.insert(crepe)
        model.searchText = "  crepe "
        #expect(titles(model.content(for: recipes + [crepe])) == ["Crêpes"])
    }

    @Test("a blank search shows everything")
    func blankSearch() {
        model.searchText = "   "
        #expect(titles(model.content(for: recipes)).count == 3)
    }

    @Test("a search with no match shows the no-results state with the trimmed query")
    func noResults() {
        model.searchText = " tiramisu "
        #expect(model.content(for: recipes) == .noResults(query: "tiramisu"))
    }

    @Test("a card shows title, total minutes and the emoji cover")
    func card() throws {
        let rice = try #require(recipes.first { $0.title == "Steamed jasmine rice" })
        let card = model.card(for: rice)
        #expect(card.id == rice.id)
        #expect(card.minutes == 45)
        #expect(card.cover == .emoji("🍚"))
        #expect(card.tint == DishTint.forEmoji("🍚"))
    }

    @Test("a card uses the recipe's photo when it has one")
    func photoCover() throws {
        let rice = try #require(recipes.first)
        rice.photo = Data([9, 9])
        #expect(model.card(for: rice).cover == .photo(Data([9, 9])))
    }

    @Test("the sample dishes get three different tints, the same on every call")
    func tints() {
        let tints = ["🍚", "🐷", "🥬"].map(DishTint.forEmoji)
        #expect(Set(tints).count == 3)
        #expect(DishTint.forEmoji("🐷") == DishTint.forEmoji("🐷"))
        #expect(DishTint.forEmoji("") == DishTint.forEmoji(""))
    }

    // MARK: Tonight

    private func session(_ status: CookSessionStatus, serveAt: Date?, plan: [PlannedStep] = [], created: Double = 0, recipes picked: [Recipe]) -> CookSession {
        let s = CookSession(targetServeAt: serveAt, createdAt: Date(timeIntervalSinceReferenceDate: created))
        container.mainContext.insert(s)
        s.recipes = picked
        s.plan = plan
        s.status = status
        return s
    }

    @Test("no active session means no Tonight card")
    func noTonight() {
        let done = session(.finished, serveAt: Date(), recipes: recipes)
        #expect(model.tonight(from: []) == nil)
        #expect(model.tonight(from: [done]) == nil)
    }

    @Test("a planned session shows its dishes and serve time")
    func plannedTonight() {
        let seven = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let s = session(.planned, serveAt: seven, recipes: recipes)
        #expect(model.tonight(from: [s]) == TonightModel(emojis: ["🥬", "🐷", "🍚"], dishCount: 3, readyAt: seven))
    }

    @Test("a start-now session is ready when its plan ends")
    func startNowTonight() {
        let end = Date(timeIntervalSinceReferenceDate: 900_000)
        let plan = [PlannedStep(stepID: UUID(), start: end.addingTimeInterval(-600), end: end, equipmentUnit: nil)]
        let s = session(.cooking, serveAt: nil, plan: plan, recipes: [recipes[0]])
        #expect(model.tonight(from: [s], now: end)?.readyAt == end)
        #expect(model.tonight(from: [s], now: end)?.dishCount == 1)
    }

    @Test("a plan with neither serve time nor timeline still shows, without a time")
    func noServeInfo() {
        let s = session(.planned, serveAt: nil, recipes: recipes)
        #expect(model.tonight(from: [s])?.dishCount == 3)
        #expect(model.tonight(from: [s])?.readyAt == nil)
        #expect(model.tonight(from: [session(.planned, serveAt: nil, recipes: [])]) == nil)
    }

    @Test("the newest active session wins")
    func newestWins() {
        let older = session(.planned, serveAt: Date(timeIntervalSinceReferenceDate: 1), created: 1, recipes: [recipes[0]])
        let newer = session(.planned, serveAt: Date(timeIntervalSinceReferenceDate: 2), created: 2, recipes: [recipes[1]])
        #expect(model.tonight(from: [older, newer])?.readyAt == Date(timeIntervalSinceReferenceDate: 2))
    }
}
