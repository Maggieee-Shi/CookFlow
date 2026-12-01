import Foundation
import SwiftData
import Testing
@testable import CookFlowCore

@MainActor
@Suite("Cook photos and covers")
struct CookPhotoTests {
    let container: ModelContainer
    let context: ModelContext
    let pork: Recipe
    let rice: Recipe
    let day = Date(timeIntervalSinceReferenceDate: 820_000_000)

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        pork = Recipe(title: "Pork", emoji: "🐷")
        rice = Recipe(title: "Rice", emoji: "🍚")
        context.insert(pork)
        context.insert(rice)
    }

    private func cook(_ recipes: [Recipe], at date: Date, photo: Data? = nil, coverFor: [Recipe] = []) -> CookSession {
        let session = CookSession(targetServeAt: nil, createdAt: date)
        context.insert(session)
        session.recipes = recipes
        session.status = .finished
        if let photo {
            let cookPhoto = CookPhoto(image: photo, takenAt: date)
            context.insert(cookPhoto)
            session.photos = [cookPhoto]
            for recipe in coverFor { recipe.coverPhoto = cookPhoto }
        }
        return session
    }

    @Test("with no photos the cover is the emoji, or the capture photo")
    func noPhotos() {
        #expect(pork.cover == .emoji("🐷"))
        pork.photo = Data([9])
        #expect(pork.cover == .photo(Data([9])))
    }

    @Test("the photo saved as cover replaces the capture photo")
    func chosenCover() {
        pork.photo = Data([9])
        _ = cook([pork, rice], at: day, photo: Data([1]), coverFor: [pork])
        #expect(pork.cover == .photo(Data([1])))
        #expect(pork.coverPhoto?.coverFor?.contains { $0 === pork } == true)
    }

    @Test("a newer photo saved as cover replaces the older cover")
    func newerCover() {
        _ = cook([pork], at: day, photo: Data([1]), coverFor: [pork])
        _ = cook([pork], at: day.addingTimeInterval(86_400), photo: Data([2]), coverFor: [pork])
        #expect(pork.cover == .photo(Data([2])))
    }

    @Test("a newer photo the dish was unticked for doesn't replace its cover")
    func pickedBeatsLatest() {
        _ = cook([pork], at: day, photo: Data([1]), coverFor: [pork])
        _ = cook([pork], at: day.addingTimeInterval(86_400), photo: Data([2]))
        #expect(pork.cover == .photo(Data([1])))
    }

    @Test("a dish unticked for a meal's photo keeps its own cover, but the photo is in its cooks")
    func unticked() {
        rice.photo = Data([9])
        _ = cook([pork, rice], at: day, photo: Data([1]), coverFor: [pork])
        #expect(rice.cover == .photo(Data([9])))
        #expect(pork.cover == .photo(Data([1])))
        #expect(rice.cookPhotos.map(\.image) == [Data([1])])
        let bare = Recipe(title: "Greens", emoji: "🥬")
        context.insert(bare)
        _ = cook([bare], at: day, photo: Data([2]))
        #expect(bare.cover == .emoji("🥬"))
    }

    @Test("cook photos are listed newest first")
    func cookPhotosOrder() {
        _ = cook([rice], at: day, photo: Data([1]))
        _ = cook([rice], at: day.addingTimeInterval(86_400), photo: Data([2]))
        #expect(rice.cookPhotos.map(\.image) == [Data([2]), Data([1])])
    }

    @Test("finished cooks are counted, newest first; planned ones are not")
    func finishedCooks() {
        let first = cook([pork], at: day)
        let second = cook([pork], at: day.addingTimeInterval(86_400))
        let planned = CookSession(targetServeAt: nil, createdAt: day.addingTimeInterval(2 * 86_400))
        context.insert(planned)
        planned.recipes = [pork]
        #expect(pork.finishedCooks.map(\.id) == [second.id, first.id])
    }

    @Test("deleting a cook deletes its photos and the cover falls back")
    func deleteSession() throws {
        let session = cook([pork], at: day, photo: Data([1]), coverFor: [pork])
        try context.save()
        context.delete(session)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<CookPhoto>()).isEmpty)
        #expect(pork.cover == .emoji("🐷"))
    }

    @Test("photo, note and cover survive a reopen")
    func roundTrip() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CookPhotoTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let file = url.appendingPathComponent("store.sqlite")
        do {
            let container = try CookFlowStore.makeContainer(.file(file))
            let context = container.mainContext
            let recipe = Recipe(title: "Pork", emoji: "🐷")
            context.insert(recipe)
            let session = CookSession(targetServeAt: nil, createdAt: day)
            context.insert(session)
            session.recipes = [recipe]
            session.note = "A bit too sweet"
            let photo = CookPhoto(image: Data(repeating: 7, count: 300_000), takenAt: day)
            context.insert(photo)
            session.photos = [photo]
            recipe.coverPhoto = photo
            try context.save()
        }
        let reopened = try CookFlowStore.makeContainer(.file(file))
        let context = reopened.mainContext
        let session = try #require(try context.fetch(FetchDescriptor<CookSession>()).first)
        #expect(session.note == "A bit too sweet")
        let recipe = try #require(session.recipes?.first)
        #expect(recipe.cover == .photo(Data(repeating: 7, count: 300_000)))
        #expect(session.photos?.first?.takenAt == day)
    }
}
