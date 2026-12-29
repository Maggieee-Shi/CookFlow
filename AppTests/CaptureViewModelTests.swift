import CookFlowCore
import Foundation
import RecipeAI
import Testing
import UIKit
@testable import CookFlow

/// Records what the capture screen asked for.
private actor Calls {
    var ocr = 0
    var fetched: [URL] = []
    func addOCR() { ocr += 1 }
    func addFetch(_ url: URL) { fetched.append(url) }
}

private struct StubPages: RecipePageReading {
    let calls: Calls
    func recipe(from url: URL) async throws -> SourceRecipe {
        await calls.addFetch(url)
        return SourceRecipe(title: "Mapo tofu", servings: 4, ingredients: ["400 g tofu", "1 tbsp doubanjiang"], steps: ["Cube the tofu.", "Simmer 5 minutes."], url: url, siteName: "Example Kitchen")
    }
}

private func photo() -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { ctx in
        UIColor.orange.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
    }
}

@MainActor
@Suite("Capture view model")
struct CaptureViewModelTests {
    fileprivate let calls = Calls()

    fileprivate func model(_ generator: MockRecipeGenerator = MockRecipeGenerator(), ocrText: String = "Mapo tofu 18") -> CaptureViewModel {
        let calls = self.calls
        return CaptureViewModel(
            generator: generator,
            readText: { _ in await calls.addOCR(); return ocrText },
            pages: StubPages(calls: calls)
        )
    }

    @Test("starts on dish photo when the model can see photos, on paste otherwise")
    func defaultSource() {
        #expect(model().source == .dishPhoto)
        #expect(model(MockRecipeGenerator(supportsPhotos: false)).source == .pasteText)
    }

    @Test("without Apple Intelligence only paste and type are available")
    func unavailable() {
        let m = model(MockRecipeGenerator(isAvailable: false, supportsPhotos: false))
        #expect(!m.isEnabled(.dishPhoto))
        #expect(!m.isEnabled(.menuPhoto))
        #expect(m.isEnabled(.pasteText))
        #expect(m.isEnabled(.typeIt))
        m.select(.dishPhoto)
        #expect(m.source == .pasteText)
        #expect(m.draftButtonTitle == "Read recipe")
    }

    @Test("the button is enabled only when there's something to draft from")
    func canDraft() {
        let m = model()
        #expect(!m.canDraft)
        m.photo = photo()
        #expect(m.canDraft)
        m.select(.pasteText)
        #expect(!m.canDraft)
        m.pastedText = "  "
        #expect(!m.canDraft)
        m.pastedText = "Fried rice"
        #expect(m.canDraft)
        m.select(.typeIt)
        #expect(m.canDraft)
        #expect(m.draftButtonTitle == "Start typing")
    }

    @Test("a dish photo becomes an AI draft that keeps the photo as its cover")
    func dishPhoto() async throws {
        let m = model()
        m.photo = photo()
        m.note = "spicy"
        let draft = try #require(await m.makeDraft())
        #expect(draft.isAIDraft)
        #expect(draft.source == .photo)
        #expect(draft.photo != nil)
        #expect(m.phase == .editing)
    }

    @Test("a menu photo is read with text recognition, then drafted")
    func menuPhoto() async throws {
        let m = model()
        m.select(.menuPhoto)
        m.photo = photo()
        let draft = try #require(await m.makeDraft())
        #expect(draft.source == .menu)
        #expect(await calls.ocr == 1)
    }

    @Test("a menu photo with no readable text explains what to do")
    func menuPhotoNoText() async {
        let m = model(ocrText: "   ")
        m.select(.menuPhoto)
        m.photo = photo()
        #expect(await m.makeDraft() == nil)
        guard case .failed(let message) = m.phase else { Issue.record("expected failure"); return }
        #expect(message.contains("menu"))
    }

    @Test("pasted text is drafted by the model when it's available")
    func pasteWithAI() async throws {
        let m = model()
        m.select(.pasteText)
        m.pastedText = "Pork belly braised in soy sauce"
        let draft = try #require(await m.makeDraft())
        #expect(draft.title == MockRecipeGenerator.sampleDraft.title)
        #expect(draft.source == .ai)
    }

    @Test("without the model, pasted text is read line by line")
    func pasteWithoutAI() async throws {
        let m = model(MockRecipeGenerator(isAvailable: false, supportsPhotos: false))
        m.pastedText = "Egg fried rice\n300 g rice\n2 eggs\n1. Fry the eggs.\n2. Add the rice and fry 5 minutes."
        let draft = try #require(await m.makeDraft())
        #expect(draft.title == "Egg fried rice")
        #expect(draft.ingredients.count == 2)
        #expect(draft.steps.count == 2)
    }

    @Test("a pasted link keeps the author's steps, and the draft remembers the page")
    func pasteLink() async throws {
        let m = model()
        m.select(.pasteText)
        m.pastedText = " https://example.com/mapo-tofu "
        #expect(m.pastedLink?.host == "example.com")
        let draft = try #require(await m.makeDraft())
        #expect(draft.source == .link)
        #expect(draft.sourceURL == "https://example.com/mapo-tofu")
        #expect(draft.sourceName == "Example Kitchen")
        #expect(draft.steps.map(\.text) == ["Cube the tofu.", "Simmer 5 minutes."])
        #expect(await calls.fetched.map(\.host) == ["example.com"])
    }

    @Test("a link with a few words around it counts; a long text that mentions one doesn't")
    func linkInWords() {
        let m = model()
        m.pastedText = "Look at this mapo tofu https://example.com/mapo-tofu"
        #expect(m.pastedLink?.path() == "/mapo-tofu")
        m.pastedText = "ftp://example.com/x"
        #expect(m.pastedLink == nil)
        m.pastedText = "Mapo tofu\n400 g tofu\n1 tbsp doubanjiang\n1. Cube it.\n2. Simmer it.\nFrom https://example.com/mapo-tofu"
        #expect(m.pastedLink == nil)
    }

    @Test("type it opens a blank recipe")
    func typeIt() async throws {
        let m = model()
        m.select(.typeIt)
        let draft = try #require(await m.makeDraft())
        #expect(draft.title.isEmpty)
        #expect(draft.steps.isEmpty)
        #expect(!draft.isAIDraft)
    }

    @Test("a model failure shows its message and can be retried")
    func failure() async {
        let m = model(MockRecipeGenerator(result: .failure(.generationFailed("the text is too long."))))
        m.select(.pasteText)
        m.pastedText = "x"
        #expect(await m.makeDraft() == nil)
        #expect(m.phase == .failed("Couldn't draft a recipe: the text is too long."))
        m.select(.pasteText)
        #expect(m.phase == .editing)
    }

    @Test("photos are shrunk before saving")
    func resize() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f
        }()).image { ctx in UIColor.green.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000)) }
        let data = try #require(ImageResizer.jpegData(big))
        let back = try #require(UIImage(data: data))
        #expect(max(back.size.width, back.size.height) <= 2048)
    }
}
