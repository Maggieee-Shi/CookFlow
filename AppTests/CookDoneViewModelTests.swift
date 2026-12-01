import CookFlowCore
import Foundation
import SwiftData
import Testing
import UIKit
@testable import CookFlow

@MainActor
@Suite("Dinner's served")
struct CookDoneViewModelTests {
    let container: ModelContainer
    let context: ModelContext
    let session: CookSession
    let recipes: [Recipe]
    let now = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        recipes = SampleData.insertRecipes(into: context)
        session = CookSession(targetServeAt: nil, createdAt: now)
        context.insert(session)
        session.recipes = recipes
        session.status = .finished
        try context.save()
    }

    private func image(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test("the headline counts dishes and says on time or how late")
    func headline() {
        #expect(CookDoneViewModel(session: session, minutesLate: 0).headline == "\(recipes.count) dishes, right on time.")
        #expect(CookDoneViewModel(session: session, minutesLate: 1).headline.hasSuffix("right on time."))
        #expect(CookDoneViewModel(session: session, minutesLate: 12).headline == "\(recipes.count) dishes, 12 min later than planned.")
        #expect(CookDoneViewModel(session: session, minutesLate: -5).minutesLate == 0)
        session.recipes = [recipes[0]]
        #expect(CookDoneViewModel(session: session, minutesLate: 0).headline == "1 dish, right on time.")
    }

    @Test("every dish is picked for the cover to start with; tapping toggles")
    func picks() throws {
        let model = CookDoneViewModel(session: session, minutesLate: 0)
        #expect(model.coverFor == Set(recipes.map(\.id)))
        let first = try #require(recipes.first)
        model.toggleCover(first)
        #expect(!model.coverFor.contains(first.id))
        model.toggleCover(first)
        #expect(model.coverFor.contains(first.id))
    }

    @Test("saving makes the photo the cover of the picked dishes only, and keeps the note")
    func save() throws {
        let model = CookDoneViewModel(session: session, minutesLate: 0)
        let skipped = try #require(recipes.last)
        let picked = recipes.filter { $0.id != skipped.id }
        skipped.coverPhoto = nil
        model.toggleCover(skipped)
        model.photo = image(400, 300)
        model.note = "  Pork was perfect  "
        #expect(model.save(context: context, now: now))

        let photo = try #require(session.photos?.first)
        #expect(photo.takenAt == now)
        #expect(session.note == "Pork was perfect")
        for recipe in picked {
            #expect(recipe.coverPhoto === photo)
            #expect(recipe.cover == .photo(try #require(photo.image)))
        }
        #expect(skipped.coverPhoto == nil)
        #expect(skipped.cover != .photo(try #require(photo.image)))
    }

    @Test("a photo saved as cover replaces the dish's capture photo")
    func replacesCapture() throws {
        let recipe = try #require(recipes.first)
        recipe.photo = Data([1, 2, 3])
        let model = CookDoneViewModel(session: session, minutesLate: 0)
        model.photo = image(100, 100)
        model.save(context: context, now: now)
        guard case .photo(let data) = recipe.cover else { Issue.record("expected a photo cover"); return }
        #expect(data != Data([1, 2, 3]))
    }

    @Test("photos are downscaled to 2048 px on the long side before saving")
    func downscaled() throws {
        let model = CookDoneViewModel(session: session, minutesLate: 0)
        model.photo = image(4032, 3024)
        model.save(context: context, now: now)
        let data = try #require(session.photos?.first?.image)
        let saved = try #require(UIImage(data: data))
        #expect(max(saved.size.width, saved.size.height) == 2048)
        #expect(min(saved.size.width, saved.size.height) == 1536)
    }

    @Test("without a photo nothing is saved; retake drops the photo but keeps picks and note")
    func noPhoto() throws {
        let model = CookDoneViewModel(session: session, minutesLate: 0)
        #expect(!model.save(context: context, now: now))
        #expect(session.photos?.isEmpty ?? true)
        model.photo = image(10, 10)
        model.note = "ok"
        let first = try #require(recipes.first)
        model.toggleCover(first)
        model.retake()
        #expect(model.photo == nil)
        #expect(model.note == "ok")
        #expect(!model.coverFor.contains(first.id))
    }
}

@MainActor
@Suite("Recipe detail, cooked")
struct RecipeDetailCookedTests {
    @Test("shows how often the dish was cooked and its photos, newest first")
    func cooked() throws {
        let container = try CookFlowStore.makeContainer(.memory)
        let context = container.mainContext
        let recipe = Recipe(title: "Pork", emoji: "🐷")
        context.insert(recipe)
        let model = RecipeDetailViewModel(recipe: recipe)
        #expect(model.cookedText == nil)
        #expect(model.cookedPhotos.isEmpty)

        let day = Date(timeIntervalSinceReferenceDate: 820_000_000)
        for (offset, byte) in [(0.0, UInt8(1)), (86_400.0, 2)] {
            let session = CookSession(targetServeAt: nil, createdAt: day.addingTimeInterval(offset))
            context.insert(session)
            session.recipes = [recipe]
            session.status = .finished
            let photo = CookPhoto(image: Data([byte]), takenAt: day.addingTimeInterval(offset))
            context.insert(photo)
            session.photos = [photo]
        }
        #expect(model.cookedText == "Cooked 2 times")
        #expect(model.cookedPhotos.map(\.image) == [Data([2]), Data([1])])
        (recipe.cookSessions ?? []).first?.status = .cooking
        #expect(model.cookedText == "Cooked once")
    }
}
