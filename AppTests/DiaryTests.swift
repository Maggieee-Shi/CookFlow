import CookFlowCore
import Foundation
import SwiftData
import Testing
@testable import CookFlow

@MainActor
@Suite("Diary")
struct DiaryTests {
    let container: ModelContainer
    let context: ModelContext
    let pork: Recipe
    let rice: Recipe
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        return c
    }

    init() throws {
        container = try CookFlowStore.makeContainer(.memory)
        context = container.mainContext
        pork = Recipe(title: "Pork", emoji: "🐷", createdAt: Date(timeIntervalSinceReferenceDate: 0))
        rice = Recipe(title: "Rice", emoji: "🍚", createdAt: Date(timeIntervalSinceReferenceDate: 1))
        context.insert(pork)
        context.insert(rice)
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 19) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h)) ?? .distantPast
    }

    @discardableResult
    private func meal(_ recipes: [Recipe], finished: Date, status: CookSessionStatus = .finished, note: String = "", photos: [(Data, Date)] = []) -> CookSession {
        let session = CookSession(targetServeAt: nil, createdAt: finished.addingTimeInterval(-3600))
        context.insert(session)
        session.recipes = recipes
        session.status = status
        session.note = note
        session.progress = [StepProgress(stepID: UUID(), startedAt: finished.addingTimeInterval(-600), finishedAt: finished)]
        session.photos = photos.map { data, at in
            let photo = CookPhoto(image: data, takenAt: at)
            context.insert(photo)
            return photo
        }
        return session
    }

    @Test("only finished meals, newest first, with dishes, note and latest photo")
    func entries() {
        let older = meal([pork, rice], finished: date(2026, 11, 23), note: "Good")
        meal([rice], finished: date(2026, 11, 29), photos: [(Data([1]), date(2026, 11, 29)), (Data([2]), date(2026, 11, 29, 20))])
        meal([pork], finished: date(2026, 11, 30), status: .cooking)
        meal([pork], finished: date(2026, 11, 30), status: .planned)
        let list = Diary.entries(from: (try? context.fetch(FetchDescriptor<CookSession>())) ?? [])
        #expect(list.count == 2)
        #expect(list.map(\.date) == [date(2026, 11, 29), date(2026, 11, 23)])
        #expect(list[0].photo == Data([2]))
        #expect(list[1].id == older.id)
        #expect(list[1].emojis == ["🐷", "🍚"])
        #expect(list[1].dishTitles == ["Pork", "Rice"])
        #expect(list[1].note == "Good")
        #expect(list[1].photo == nil)
    }

    @Test("a meal with no finished steps is dated when it was made")
    func dateFallback() {
        let session = meal([pork], finished: date(2026, 11, 2))
        session.progress = []
        #expect(Diary.entry(session).date == session.createdAt)
    }

    @Test("filtered to one dish for its See all")
    func filtered() {
        meal([pork, rice], finished: date(2026, 11, 23))
        meal([rice], finished: date(2026, 11, 29))
        let sessions = (try? context.fetch(FetchDescriptor<CookSession>())) ?? []
        #expect(Diary.entries(from: sessions, recipe: pork).count == 1)
        #expect(Diary.entries(from: sessions, recipe: rice).count == 2)
    }

    @Test("grouped by month; months from other years show the year")
    func sections() {
        meal([pork], finished: date(2026, 11, 29))
        meal([pork], finished: date(2026, 11, 3))
        meal([pork], finished: date(2026, 10, 30))
        meal([pork], finished: date(2025, 12, 24))
        let entries = Diary.entries(from: (try? context.fetch(FetchDescriptor<CookSession>())) ?? [])
        let sections = Diary.sections(entries, now: date(2026, 12, 1), calendar: calendar)
        #expect(sections.map { $0.entries.count } == [2, 1, 1])
        #expect(sections[0].title == date(2026, 11, 1).formatted(.dateTime.month(.wide)))
        #expect(sections[2].title == date(2025, 12, 1).formatted(.dateTime.month(.wide).year()))
        #expect(sections[2].title.contains("2025"))
        #expect(!sections[0].title.contains("2026"))
    }

    @Test("nothing finished means no sections, for the empty state")
    func empty() {
        meal([pork], finished: date(2026, 11, 29), status: .cooking)
        let entries = Diary.entries(from: (try? context.fetch(FetchDescriptor<CookSession>())) ?? [])
        #expect(entries.isEmpty)
        #expect(Diary.sections(entries).isEmpty)
    }

    @Test("meal count text")
    func countText() {
        #expect(Diary.countText(1) == "1 meal")
        #expect(Diary.countText(12) == "12 meals")
    }
}
