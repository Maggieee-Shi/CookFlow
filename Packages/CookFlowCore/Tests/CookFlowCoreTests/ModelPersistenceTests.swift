import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

/// A store on disk in a fresh temp folder, so a test can close it and open it again.
private struct TempStore {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("CookFlowTests-\(UUID().uuidString)")
        .appendingPathComponent("store.sqlite")

    init() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    func open() throws -> ModelContainer {
        try CookFlowStore.makeContainer(.file(url))
    }
}

@MainActor
@Suite("SwiftData models save and reload")
struct ModelPersistenceTests {
    @Test("a recipe with ingredients, ordered steps and step dependencies survives a reopen")
    func recipeRoundTrip() throws {
        let store = try TempStore()
        let recipeID: UUID
        do {
            let container = try store.open()
            let context = container.mainContext
            let recipe = Recipe(title: "Rice", servings: 4, tags: ["side", "weeknight"], source: .link, notes: "jasmine")
            recipe.photo = Data([1, 2, 3])
            context.insert(recipe)
            recipe.ingredients = [
                Ingredient(order: 0, name: "Jasmine rice", quantity: 300, unit: "g", category: .pantry),
                Ingredient(order: 1, name: "Scallion", quantity: 1, unit: nil, category: .produce, isOptional: true),
            ]
            let wash = Step(order: 0, text: "Wash rice", durationMin: 5, activeMin: 5)
            let cook = Step(order: 1, text: "Cook", durationMin: 40, activeMin: 1, equipment: .riceCooker, canHoldMin: 15)
            recipe.steps = [cook, wash]  // stored order must not matter
            cook.dependsOn = [wash]
            try context.save()
            recipeID = recipe.id
        }

        let container = try store.open()
        let context = container.mainContext
        let recipe = try #require(try context.fetch(FetchDescriptor<Recipe>()).first)
        #expect(recipe.id == recipeID)
        #expect(recipe.title == "Rice")
        #expect(recipe.servings == 4)
        #expect(recipe.tags == ["side", "weeknight"])
        #expect(recipe.source == .link)
        #expect(recipe.notes == "jasmine")
        #expect(recipe.photo == Data([1, 2, 3]))

        let ingredients = recipe.orderedIngredients
        #expect(ingredients.map(\.name) == ["Jasmine rice", "Scallion"])
        #expect(ingredients[0].quantity == 300)
        #expect(ingredients[0].unit == "g")
        #expect(ingredients[0].category == .pantry)
        #expect(ingredients[1].unit == nil)
        #expect(ingredients[1].isOptional)

        let steps = recipe.orderedSteps
        #expect(steps.map(\.text) == ["Wash rice", "Cook"])
        #expect(steps[1].durationMin == 40)
        #expect(steps[1].activeMin == 1)
        #expect(steps[1].equipment == .riceCooker)
        #expect(steps[1].canHoldMin == 15)
        #expect(steps[0].equipment == nil)
        #expect(steps[1].dependsOn?.map(\.id) == [steps[0].id])
        #expect(steps[0].dependents?.map(\.id) == [steps[1].id])
        #expect(steps.allSatisfy { $0.recipe?.id == recipeID })
    }

    @Test("deleting a recipe deletes its ingredients and steps")
    func cascadeDelete() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        let recipe = Recipe(title: "Soup")
        context.insert(recipe)
        recipe.ingredients = [Ingredient(order: 0, name: "Water", quantity: 1, unit: "l", category: .other)]
        recipe.steps = [Step(order: 0, text: "Boil", durationMin: 10)]
        try context.save()

        context.delete(recipe)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Ingredient>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Step>()) == 0)
    }

    @Test("equipment and pantry items survive a reopen")
    func equipmentAndPantry() throws {
        let store = try TempStore()
        let confirmed = Date(timeIntervalSinceReferenceDate: 800_000_000)
        do {
            let container = try store.open()
            let context = container.mainContext
            context.insert(Equipment(kind: .burner, count: 4))
            context.insert(PantryItem(name: "Soy sauce", alwaysHave: true, lastConfirmed: confirmed))
            context.insert(PantryItem(name: "Basil"))
            try context.save()
        }

        let container = try store.open()
        let context = container.mainContext
        let equipment = try #require(try context.fetch(FetchDescriptor<Equipment>()).first)
        #expect(equipment.kind == .burner)
        #expect(equipment.count == 4)
        let pantry = try context.fetch(FetchDescriptor<PantryItem>(sortBy: [SortDescriptor(\.name)]))
        #expect(pantry.map(\.name) == ["Basil", "Soy sauce"])
        #expect(pantry[0].alwaysHave == false)
        #expect(pantry[0].lastConfirmed == nil)
        #expect(pantry[1].alwaysHave)
        #expect(pantry[1].lastConfirmed == confirmed)
    }

    @Test("a cook session keeps its recipes, servings, plan and progress, so cooking can resume")
    func cookSessionRoundTrip() throws {
        let store = try TempStore()
        let serveAt = Date(timeIntervalSinceReferenceDate: 800_010_000)
        let stepID = UUID(), otherID = UUID()
        let planned = [
            PlannedStep(stepID: stepID, start: serveAt.addingTimeInterval(-600), end: serveAt, equipmentUnit: 1),
            PlannedStep(stepID: otherID, start: serveAt.addingTimeInterval(-300), end: serveAt, equipmentUnit: nil),
        ]
        do {
            let container = try store.open()
            let context = container.mainContext
            let rice = Recipe(title: "Rice"), fry = Recipe(title: "Stir-fry")
            context.insert(rice)
            context.insert(fry)
            let session = CookSession(targetServeAt: serveAt)
            context.insert(session)
            session.recipes = [rice, fry]
            session.setServings(3, for: rice)
            session.setServings(2, for: fry)
            session.plan = planned
            session.status = .cooking
            session.markStarted(stepID, at: serveAt.addingTimeInterval(-590))
            session.markFinished(otherID, at: serveAt.addingTimeInterval(-10))
            try context.save()
        }

        let container = try store.open()
        let context = container.mainContext
        let session = try #require(try context.fetch(FetchDescriptor<CookSession>()).first)
        let recipes = (session.recipes ?? []).sorted { $0.title < $1.title }
        #expect(recipes.map(\.title) == ["Rice", "Stir-fry"])
        #expect(session.servings(for: recipes[0]) == 3)
        #expect(session.servings(for: recipes[1]) == 2)
        #expect(session.targetServeAt == serveAt)
        #expect(session.plan == planned)
        #expect(session.status == .cooking)
        #expect(session.inProgress == [stepID: serveAt.addingTimeInterval(-590)])
        #expect(session.finished == [otherID: serveAt.addingTimeInterval(-10)])
        #expect(recipes[0].cookSessions?.count == 1)
    }

    @Test("a start-now session has no target serve time")
    func startNowSession() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        context.insert(CookSession(targetServeAt: nil))
        try context.save()
        let session = try #require(try context.fetch(FetchDescriptor<CookSession>()).first)
        #expect(session.targetServeAt == nil)
        #expect(session.status == .planned)
    }
}

@MainActor
@Suite("Model helpers")
struct ModelHelperTests {
    @Test("servings default to the recipe's own; setting them again replaces the old value")
    func servingsDefaultsAndReplace() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        let recipe = Recipe(title: "Braise", servings: 6)
        let session = CookSession(targetServeAt: nil)
        context.insert(recipe)
        context.insert(session)
        #expect(session.servings(for: recipe) == 6)
        session.setServings(2, for: recipe)
        session.setServings(4, for: recipe)
        #expect(session.servings(for: recipe) == 4)
        #expect(session.servingsByRecipe.count == 1)
    }

    @Test("finishing a step that was in progress moves it from in progress to finished")
    func startThenFinish() {
        let session = CookSession(targetServeAt: nil)
        let id = UUID()
        let start = Date(timeIntervalSinceReferenceDate: 1000), end = Date(timeIntervalSinceReferenceDate: 2000)
        session.markStarted(id, at: start)
        session.markFinished(id, at: end)
        #expect(session.inProgress.isEmpty)
        #expect(session.finished == [id: end])
        #expect(session.progress == [StepProgress(stepID: id, startedAt: start, finishedAt: end)])
    }

    @Test("unknown stored values read back as safe defaults")
    func unknownRawValues() {
        let recipe = Recipe(title: "X")
        recipe.sourceRaw = "fax"
        #expect(recipe.source == .text)
        let ingredient = Ingredient(order: 0, name: "Y", quantity: 1, unit: nil, category: .dairy)
        ingredient.categoryRaw = "spaceship"
        #expect(ingredient.category == .other)
        let step = Step(order: 0, text: "Z", durationMin: 1, equipment: .oven)
        step.equipmentRaw = "teleporter"
        #expect(step.equipment == nil)
        let equipment = Equipment(kind: .wok, count: 1)
        equipment.kindRaw = "laser"
        #expect(equipment.kind == nil)
        let session = CookSession(targetServeAt: nil)
        session.statusRaw = "lost"
        #expect(session.status == .planned)
    }

    @Test("setters write the raw values")
    func setters() {
        let recipe = Recipe(title: "X")
        recipe.source = .menu
        #expect(recipe.sourceRaw == "menu")
        let ingredient = Ingredient(order: 0, name: "Y", quantity: 1, unit: nil, category: .dairy)
        ingredient.category = .frozen
        #expect(ingredient.categoryRaw == "frozen")
        let step = Step(order: 0, text: "Z", durationMin: 1)
        step.equipment = .steamer
        #expect(step.equipmentRaw == "steamer")
        step.equipment = nil
        #expect(step.equipmentRaw == nil)
        let equipment = Equipment(kind: .wok, count: 1)
        equipment.kind = .oven
        #expect(equipment.kindRaw == "oven")
        let session = CookSession(targetServeAt: nil)
        session.status = .finished
        #expect(session.statusRaw == "finished")
    }
}

@Suite("CloudKit-compatible schema")
struct CloudKitSchemaTests {
    @Test("no unique attributes, every attribute optional or defaulted, every relationship optional with an inverse")
    func cloudKitRules() {
        let schema = CookFlowStore.schema
        #expect(schema.entities.count == 7)
        for entity in schema.entities {
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(attribute.isOptional || attribute.defaultValue != nil, "\(entity.name).\(attribute.name) needs a default")
            }
            for relationship in entity.relationships {
                #expect(relationship.isOptional, "\(entity.name).\(relationship.name) must be optional")
                #expect(relationship.inverseName != nil, "\(entity.name).\(relationship.name) needs an inverse")
                #expect(relationship.deleteRule != .deny, "\(entity.name).\(relationship.name) uses deny")
            }
        }
    }
}
