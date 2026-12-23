import CookFlowCore
import Foundation
import Observation
import RecipeAI
import UIKit

@MainActor
@Observable
final class CaptureViewModel {
    enum Source: CaseIterable { case dishPhoto, menuPhoto, pasteText, typeIt }

    enum Phase: Equatable {
        case editing
        case drafting
        case failed(String)
    }

    var source: Source
    var photo: UIImage?
    var note = ""
    var pastedText = ""
    private(set) var phase: Phase = .editing

    let generator: any RecipeGenerating
    private let readText: @Sendable (CGImage) async throws -> String
    private let fetcher: any LinkTextFetching
    private var running: Task<RecipeDraft?, Never>?

    init(
        generator: any RecipeGenerating,
        readText: @escaping @Sendable (CGImage) async throws -> String = { try await TextRecognizer.text(in: $0) },
        fetcher: any LinkTextFetching = WebPageTextFetcher()
    ) {
        self.generator = generator
        self.readText = readText
        self.fetcher = fetcher
        source = generator.supportsPhotos ? .dishPhoto : .pasteText
    }

    var aiAvailable: Bool { generator.isAvailable }

    /// Photo sources need the model (and, for dish photos, its vision capability).
    func isEnabled(_ source: Source) -> Bool {
        switch source {
        case .dishPhoto: generator.supportsPhotos
        case .menuPhoto: generator.isAvailable
        case .pasteText, .typeIt: true
        }
    }

    func select(_ source: Source) {
        guard isEnabled(source) else { return }
        self.source = source
        if case .failed = phase { phase = .editing }
    }

    var canDraft: Bool {
        guard phase != .drafting else { return false }
        switch source {
        case .dishPhoto, .menuPhoto: return photo != nil
        case .pasteText: return !pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .typeIt: return true
        }
    }

    var draftButtonTitle: String {
        switch source {
        case .typeIt: String(localized: "Start typing")
        case .pasteText where !aiAvailable: String(localized: "Read recipe")
        default: String(localized: "Draft recipe")
        }
    }

    var draftingMessage: String {
        switch source {
        case .dishPhoto: String(localized: "Reading the photo on your iPhone. This takes a few seconds.")
        case .menuPhoto: String(localized: "Reading the menu on your iPhone. This takes a few seconds.")
        case .pasteText, .typeIt: String(localized: "Reading the recipe on your iPhone. This takes a few seconds.")
        }
    }

    /// The pasted text, if it's just one link.
    var pastedLink: URL? {
        let text = pastedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: \.isWhitespace), let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else { return nil }
        return url
    }

    /// Makes a draft from the chosen source. Nil if it failed or was cancelled; the
    /// failure message is in `phase`.
    func makeDraft() async -> RecipeDraft? {
        guard canDraft else { return nil }
        phase = .drafting
        let task = Task { () -> RecipeDraft? in
            do {
                let draft = try await self.draftForCurrentSource()
                try Task.checkCancellation()
                self.phase = .editing
                return draft
            } catch is CancellationError {
                self.phase = .editing
                return nil
            } catch {
                self.phase = .failed(Self.message(for: error))
                return nil
            }
        }
        running = task
        return await task.value
    }

    func cancel() {
        running?.cancel()
        running = nil
        phase = .editing
    }

    private func draftForCurrentSource() async throws -> RecipeDraft {
        switch source {
        case .typeIt:
            return .blank()
        case .dishPhoto:
            guard let photo, let image = photo.cgImage else { throw RecipeAIError.nothingToDraft }
            let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
            var draft = try await generator.recipe(from: image, note: cleanNote.isEmpty ? nil : cleanNote)
            draft.photo = ImageResizer.jpegData(photo)
            draft.source = .photo
            return draft
        case .menuPhoto:
            guard let photo, let image = photo.cgImage else { throw RecipeAIError.nothingToDraft }
            var text = try await readText(image).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw MenuReadError() }
            let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanNote.isEmpty { text += "\nThe dish I want: \(cleanNote)" }
            var draft = try await generator.recipe(fromText: text)
            draft.source = .menu
            return draft
        case .pasteText:
            let link = pastedLink
            var text = pastedText
            if let link { text = try await fetcher.text(from: link) }
            var draft = aiAvailable ? try await generator.recipe(fromText: text) : PlainTextRecipeParser.parse(text)
            draft.source = link == nil ? .text : .link
            return draft
        }
    }

    struct MenuReadError: LocalizedError {
        var errorDescription: String? { String(localized: "Couldn't read any text in that photo. Try a sharper, closer photo of the menu.") }
    }

    static func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

enum ImageResizer {
    /// About 1–2 MB: longest side at most `maxSide` points, JPEG quality 0.8.
    static func jpegData(_ image: UIImage, maxSide: CGFloat = 2048) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
