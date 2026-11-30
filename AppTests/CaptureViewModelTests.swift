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

private struct StubFetcher: LinkTextFetching {
    let calls: Calls
    let text: String
    func text(from url: URL) async throws -> String {
        await calls.addFetch(url)
        return text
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

    fileprivate func model(_ generator: MockRecipeGenerator = MockRecipeGenerator(), ocrText: String = "Mapo tofu 18", pageText: String = "Page recipe") -> CaptureViewModel {
        let calls = self.calls
        return CaptureViewModel(
            generator: generator,
            readText: { _ in await calls.addOCR(); return ocrText },
            fetcher: StubFetcher(calls: calls, text: pageText)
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
        #expect(draft.source == .text)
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

    @Test("a pasted link is fetched first and the draft remembers it came from a link")
    func pasteLink() async throws {
        let m = model()
        m.select(.pasteText)
        m.pastedText = " https://example.com/mapo-tofu "
        #expect(m.pastedLink?.host == "example.com")
        let draft = try #require(await m.makeDraft())
        #expect(draft.source == .link)
        #expect(await calls.fetched.map(\.host) == ["example.com"])
    }

    @Test("text with spaces isn't treated as a link")
    func notALink() {
        let m = model()
        m.pastedText = "see https://example.com for details"
        #expect(m.pastedLink == nil)
        m.pastedText = "ftp://example.com/x"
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

@Suite("Recipe pages")
struct WebPageTextFetcherTests {
    @Test("schema.org recipe data becomes plain recipe text")
    func structuredData() {
        let html = """
            <html><head><script type="application/ld+json">
            {"@context":"https://schema.org","@graph":[{"@type":"WebPage"},{"@type":"Recipe","name":"Mapo tofu","recipeYield":["4"],
            "recipeIngredient":["400 g tofu","1 tbsp doubanjiang"],
            "recipeInstructions":[{"@type":"HowToStep","text":"Cube the tofu."},{"@type":"HowToStep","text":"Simmer 5 minutes."}]}]}
            </script></head><body>Ads everywhere</body></html>
            """
        let text = WebPageTextFetcher.extract(html: html)
        #expect(text == "Mapo tofu\nServes 4\nIngredients\n400 g tofu\n1 tbsp doubanjiang\nMethod\n1. Cube the tofu.\n2. Simmer 5 minutes.")
    }

    @Test("without recipe data, the visible text is used")
    func visibleText() {
        let html = "<html><style>.x{}</style><script>var a=1</script><h1>Egg &amp; rice</h1><p>Fry it.</p></html>"
        #expect(WebPageTextFetcher.extract(html: html) == "Egg & rice\nFry it.")
    }

    @Test("only web links are fetched")
    func scheme() async {
        await #expect(throws: LinkFetchError.self) {
            try await WebPageTextFetcher().text(from: URL(string: "file:///etc/hosts")!)  // test-only force unwrap
        }
    }
}
