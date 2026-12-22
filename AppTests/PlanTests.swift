import CookFlowCore
import Foundation
import Scheduler
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Kitchen setup")
struct KitchenSetupTests {
    @Test("with nothing set, a typical kitchen is assumed")
    func defaults() {
        let kitchen = KitchenSetup.kitchen(from: [])
        #expect(kitchen.count(of: .burner) == 2)
        #expect(kitchen.count(of: .riceCooker) == 1)
        #expect(kitchen.count(of: .steamer) == 0)
    }

    @Test("saved counts override the defaults; setting again updates the same row")
    func saved() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        KitchenSetup.setCount(4, for: .burner, existing: [], in: context)
        var rows = try context.fetch(FetchDescriptor<Equipment>())
        #expect(KitchenSetup.kitchen(from: rows).count(of: .burner) == 4)
        KitchenSetup.setCount(99, for: .burner, existing: rows, in: context)
        rows = try context.fetch(FetchDescriptor<Equipment>())
        #expect(rows.count == 1)
        #expect(KitchenSetup.kitchen(from: rows).count(of: .burner) == KitchenSetup.countRange.upperBound)
    }
}

@MainActor
@Suite("Timeline planner")
struct TimelinePlannerTests {
    let container: ModelContainer
    let rice: Recipe, pork: Recipe, bokChoy: Recipe
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        let all = SampleData.insertRecipes(into: container.mainContext)
        rice = try #require(all.first { $0.title.contains("rice") })
        pork = try #require(all.first { $0.title.contains("pork") })
        bokChoy = try #require(all.first { $0.title.contains("bok choy") })
    }

    @Test("three dishes are planned to land at the serve time, one lane each")
    func threeDishes() throws {
        let serve = now.addingTimeInterval(3 * 3600)
        let preview = try TimelinePlanner.preview(recipes: [rice, pork, bokChoy], kitchen: KitchenSetup.kitchen(from: []), serveAt: serve, now: now)
        #expect(preview.serveAt == serve)
        #expect(!preview.isLaterThanAsked)
        #expect(preview.lanes.map(\.emoji) == ["🍚", "🐷", "🥬"])
        #expect(preview.lanes.map { $0.bars.count } == [2, 3, 2])
        #expect(preview.handsOnMinutes == 5 + 1 + 15 + 8 + 2 + 10 + 5)
        #expect(preview.plannedSteps.count == 7)
        #expect(preview.lanes[1].bars.map(\.label) == ["Cut", "Sear", "Add"])
        for lane in preview.lanes { #expect(lane.bars.allSatisfy { $0.end <= serve && $0.handsOnEnd <= $0.end }) }
    }

    @Test("start now begins at now")
    func startNow() throws {
        let preview = try TimelinePlanner.preview(recipes: [rice], kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: now)
        #expect(preview.startAt == now)
        #expect(preview.serveAt == now.addingTimeInterval(45 * 60))
        #expect(!preview.isLaterThanAsked)
    }

    @Test("a serve time too soon moves later and says by how much")
    func tooSoon() throws {
        let preview = try TimelinePlanner.preview(recipes: [pork], kitchen: KitchenSetup.kitchen(from: []), serveAt: now.addingTimeInterval(30 * 60), now: now)
        #expect(preview.isLaterThanAsked)
        #expect(preview.minutesLate == 38)
        #expect(preview.startAt == now)
    }

    @Test("equipment the kitchen lacks is explained in words")
    func missingEquipment() {
        #expect(throws: TimelineProblem.self) {
            try TimelinePlanner.preview(recipes: [rice], kitchen: Kitchen(equipment: [.burner: 2]), serveAt: nil, now: now)
        }
        do {
            _ = try TimelinePlanner.preview(recipes: [rice], kitchen: Kitchen(equipment: [.burner: 2]), serveAt: nil, now: now)
        } catch {
            #expect(error.message.contains("“Steamed jasmine rice”, step 2"))
            #expect(error.message.contains("rice cooker"))
        }
    }

    @Test("the axis starts and ends on quarter hours around the plan")
    func axis() throws {
        let serve = Date(timeIntervalSinceReferenceDate: 800_006_400)  // on a quarter hour
        let preview = try TimelinePlanner.preview(recipes: [rice, pork, bokChoy], kitchen: KitchenSetup.kitchen(from: []), serveAt: serve, now: now)
        let axis = preview.axis
        #expect(axis.start <= preview.startAt)
        #expect(axis.end >= preview.serveAt)
        #expect(axis.ticks.count >= 2)
        #expect(axis.ticks.allSatisfy { Int($0.timeIntervalSinceReferenceDate) % (15 * 60) == 0 })
    }

    @Test("bar labels are the step's first word")
    func labels() {
        #expect(TimelinePlanner.shortLabel("rinse the rice.") == "Rinse")
        #expect(TimelinePlanner.shortLabel("Sear, then simmer") == "Sear")
        #expect(TimelinePlanner.shortLabel("") == "")
    }
}

@MainActor
@Suite("Plan view model")
struct PlanViewModelTests {
    let container: ModelContainer
    let context: ModelContext
    let recipes: [Recipe]
    let model = PlanViewModel()

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        recipes = SampleData.insertRecipes(into: context)
    }

    private func sessions() throws -> [CookSession] { try context.fetch(FetchDescriptor<CookSession>()) }

    @Test("picking dishes creates tonight's plan with them")
    func pickCreatesPlan() throws {
        model.beginPicking(from: nil)
        model.togglePick(recipes[0]); model.togglePick(recipes[1])
        try model.applyPicks(from: recipes, sessions: sessions(), context: context)
        let tonight = try #require(PlanViewModel.tonight(in: try sessions()))
        #expect(Set(PlanViewModel.dishes(of: tonight).map(\.id)) == Set([recipes[0].id, recipes[1].id]))
    }

    @Test("unpicking removes a dish and its servings; the same plan is reused")
    func unpick() throws {
        model.beginPicking(from: nil)
        recipes.forEach(model.togglePick)
        try model.applyPicks(from: recipes, sessions: sessions(), context: context)
        let tonight = try #require(PlanViewModel.tonight(in: try sessions()))
        tonight.setServings(6, for: recipes[2])
        model.beginPicking(from: tonight)
        #expect(model.picked.count == 3)
        model.togglePick(recipes[2])
        try model.applyPicks(from: recipes, sessions: sessions(), context: context)
        #expect(try sessions().count == 1)
        #expect(PlanViewModel.dishes(of: tonight).count == 2)
        #expect(tonight.servingsByRecipe.isEmpty)
    }

    @Test("at most four dishes can be picked")
    func limit() {
        let extra = (0..<3).map { i -> Recipe in let r = Recipe(title: "Extra \(i)"); context.insert(r); return r }
        model.beginPicking(from: nil)
        (recipes + extra).forEach(model.togglePick)
        #expect(model.picked.count == 4)
        #expect(!model.canPick(extra[2]))
        #expect(model.canPick(recipes[0]))
    }

    @Test("servings change within limits and dishes can be removed")
    func editDish() throws {
        model.beginPicking(from: nil)
        model.togglePick(recipes[1])
        try model.applyPicks(from: recipes, sessions: sessions(), context: context)
        let tonight = try #require(PlanViewModel.tonight(in: try sessions()))
        model.changeServings(of: recipes[1], by: 2, in: tonight, context: context)
        #expect(tonight.servings(for: recipes[1]) == 6)
        for _ in 0..<30 { model.changeServings(of: recipes[1], by: -1, in: tonight, context: context) }
        #expect(tonight.servings(for: recipes[1]) == 1)
        model.remove(recipes[1], from: tonight, context: context)
        #expect(PlanViewModel.dishes(of: tonight).isEmpty)
    }

    @Test("a time already gone by today means tomorrow")
    func serveTomorrow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 20)))
        let seven = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 19)))
        let serve = PlanViewModel.serveDate(hourMinuteFrom: seven, now: now, calendar: calendar)
        #expect(calendar.dateComponents([.day, .hour, .minute], from: serve) == DateComponents(day: 23, hour: 19, minute: 0))
    }

    @Test("Eat at suggests 7 PM, or the next quarter hour when 7 is too soon")
    func suggestion() throws {
        let calendar = Calendar.current
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)))
        let at = { (h: Int, m: Int) in calendar.date(bySettingHour: h, minute: m, second: 0, of: day) }
        #expect(try PlanViewModel.suggestedServeTime(earliest: #require(at(17, 10))) == at(19, 0))
        #expect(try PlanViewModel.suggestedServeTime(earliest: #require(at(19, 13))) == at(19, 15))
    }

    @Test("a picked serve time is today at that hour and minute")
    func serveDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)  // some day, 22:13 UTC
        let picked = Date(timeIntervalSinceReferenceDate: 3600 * 19)  // 2001-01-01 19:00 UTC
        let serve = PlanViewModel.serveDate(hourMinuteFrom: picked, now: now, calendar: calendar)
        #expect(calendar.component(.hour, from: serve) == 19)
        #expect(calendar.isDate(serve, inSameDayAs: now))
    }

    @Test("starting to cook saves the plan and marks the session cooking")
    func start() throws {
        model.beginPicking(from: nil)
        model.togglePick(recipes[0])
        try model.applyPicks(from: recipes, sessions: sessions(), context: context)
        let tonight = try #require(PlanViewModel.tonight(in: try sessions()))
        let preview = try TimelinePlanner.preview(recipes: PlanViewModel.dishes(of: tonight), kitchen: KitchenSetup.kitchen(from: []), serveAt: nil, now: Date())
        try model.startCooking(preview, session: tonight, context: context)
        #expect(tonight.status == .cooking)
        #expect(tonight.plan.count == 2)
        // Still tonight's meal while it cooks, so Recipes and Plan agree.
        #expect(PlanViewModel.tonight(in: try sessions())?.id == tonight.id)
    }
}
