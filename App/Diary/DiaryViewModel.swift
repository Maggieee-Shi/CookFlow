import CookFlowCore
import Foundation

/// One finished meal in the diary.
struct DiaryEntry: Identifiable, Equatable {
    let id: UUID
    /// When dinner was ready: the last step's finish, else when the plan was made.
    let date: Date
    let emojis: [String]
    let dishTitles: [String]
    let note: String
    /// The latest photo from the meal, if any.
    let photo: Data?
}

/// A month of entries, newest first.
struct DiarySection: Identifiable, Equatable {
    let id: Date
    let title: String
    let entries: [DiaryEntry]
}

/// Finished cooks become diary entries: newest first, grouped by month.
enum Diary {
    @MainActor
    static func entries(from sessions: [CookSession], recipe: Recipe? = nil) -> [DiaryEntry] {
        sessions
            .filter { $0.status == .finished }
            .filter { session in recipe.map { r in (session.recipes ?? []).contains { $0.id == r.id } } ?? true }
            .map(entry)
            .sorted { $0.date > $1.date }
    }

    @MainActor
    static func entry(_ session: CookSession) -> DiaryEntry {
        let dishes = (session.recipes ?? []).sorted { $0.createdAt < $1.createdAt }
        let photo = (session.photos ?? []).sorted { $0.takenAt > $1.takenAt }.lazy.compactMap(\.image).first
        return DiaryEntry(
            id: session.id,
            date: session.progress.compactMap(\.finishedAt).max() ?? session.createdAt,
            emojis: dishes.map(\.emoji),
            dishTitles: dishes.map(\.title),
            note: session.note,
            photo: photo
        )
    }

    /// Groups entries (already newest first) by month: "November", or "November 2025"
    /// for a month outside `now`'s year.
    static func sections(_ entries: [DiaryEntry], now: Date = Date(), calendar: Calendar = .current) -> [DiarySection] {
        var sections: [DiarySection] = []
        for entry in entries {
            guard let month = calendar.dateInterval(of: .month, for: entry.date)?.start else { continue }
            if let last = sections.last, last.id == month {
                sections[sections.count - 1] = DiarySection(id: month, title: last.title, entries: last.entries + [entry])
            } else {
                let sameYear = calendar.isDate(month, equalTo: now, toGranularity: .year)
                let format: Date.FormatStyle = sameYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year()
                sections.append(DiarySection(id: month, title: month.formatted(format.locale(AppLanguage.current.locale)), entries: [entry]))
            }
        }
        return sections
    }

    /// "1 meal", "12 meals".
    static func countText(_ count: Int) -> String {
        count == 1 ? String(localized: "1 meal") : String(localized: "\(count) meals")
    }
}
