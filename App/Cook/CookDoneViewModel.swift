import CookFlowCore
import Foundation
import Observation
import SwiftData
import UIKit

/// "Dinner's served!": an optional photo that becomes the cover of the dishes the
/// cook picks, and a one-line note for the diary. Skip is always one tap.
@MainActor
@Observable
final class CookDoneViewModel {
    let session: CookSession
    /// Minutes later than the serve time the cook started with; 0 when on time or early.
    let minutesLate: Int
    var photo: UIImage?
    var note = ""
    /// Dishes the photo becomes the cover of; all of them to start with.
    var coverFor: Set<UUID>

    init(session: CookSession, minutesLate: Int) {
        self.session = session
        self.minutesLate = max(0, minutesLate)
        coverFor = Set((session.recipes ?? []).map(\.id))
    }

    /// Tonight's dishes in the order they were planned.
    var dishes: [Recipe] {
        (session.recipes ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// "3 dishes, right on time." or "2 dishes, 12 min later than planned."
    var headline: String {
        let count = dishes.count
        let dishes = count == 1 ? String(localized: "1 dish") : String(localized: "\(count) dishes")
        return minutesLate >= 2 ? String(localized: "\(dishes), \(minutesLate) min later than planned.") : String(localized: "\(dishes), right on time.")
    }

    func toggleCover(_ recipe: Recipe) {
        if coverFor.contains(recipe.id) { coverFor.remove(recipe.id) } else { coverFor.insert(recipe.id) }
    }

    /// Drops the photo to take another; the dish picks and note stay.
    func retake() { photo = nil }

    /// Saves the photo (downscaled) to the diary entry, makes it the cover of the picked
    /// dishes and keeps the note. Returns false if the photo couldn't be encoded.
    @discardableResult
    func save(context: ModelContext, now: Date = Date()) -> Bool {
        guard let photo, let data = ImageResizer.jpegData(photo) else { return false }
        let cookPhoto = CookPhoto(image: data, takenAt: now)
        context.insert(cookPhoto)
        session.photos = (session.photos ?? []) + [cookPhoto]
        for recipe in dishes where coverFor.contains(recipe.id) {
            recipe.coverPhoto = cookPhoto
        }
        session.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        try? context.save()
        return true
    }
}
