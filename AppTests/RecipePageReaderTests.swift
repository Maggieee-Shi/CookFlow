import CookFlowCore
import Foundation
import Testing
@testable import CookFlow

@Suite("Recipe pages")
struct RecipePageReaderTests {
    private let url = URL(string: "https://www.example.com/mapo")!  // test-only force unwrap

    private func page(_ json: String, head: String = "") -> String {
        "<html><head>\(head)<script type=\"application/ld+json\">\(json)</script></head><body>Ads everywhere</body></html>"
    }

    @Test("schema.org data gives the author's recipe, with sections, name-only steps, HTML and entities")
    func structured() throws {
        let html = page("""
            {"@context":"https://schema.org","@graph":[{"@type":"WebPage"},{"@type":["Recipe","Thing"],"name":"Mapo tofu &amp; rice","recipeYield":["4 servings"],
            "recipeIngredient":["400 g tofu","&frac12; tbsp doubanjiang","1 clove garlic, &#x27;crushed&#x27;"],
            "recipeInstructions":[{"@type":"HowToSection","name":"Prep","itemListElement":[{"@type":"HowToStep","text":"<p>Cube the tofu.</p>"}]},
            {"@type":"HowToStep","name":"Simmer 5 minutes."}]}]}
            """, head: "<meta property=\"og:site_name\" content=\"Example Kitchen\">")
        let recipe = try #require(RecipePageReader.recipe(html: html, url: url))
        #expect(recipe.title == "Mapo tofu & rice")
        #expect(recipe.servings == 4)
        #expect(recipe.ingredients == ["400 g tofu", "½ tbsp doubanjiang", "1 clove garlic, 'crushed'"])
        #expect(recipe.steps == ["Cube the tofu.", "Simmer 5 minutes."])
        #expect(recipe.siteName == "Example Kitchen")
        #expect(recipe.url == url)
    }

    @Test("a line break inside a JSON string and one long instruction text are both read")
    func untidy() throws {
        let html = page("{\"@type\":\"Recipe\",\"name\":\"Rice\",\"recipeIngredient\":[\"300 g\nrice\"],\"recipeInstructions\":\"<p>Rinse the rice.</p><p>Steam it.</p>\"}")
        let recipe = try #require(RecipePageReader.recipe(html: html, url: url))
        #expect(recipe.ingredients == ["300 g rice"])
        #expect(recipe.steps == ["Rinse the rice.", "Steam it."])
        #expect(recipe.siteName == "example.com")
    }

    @Test("without data, the lines under the headings are read")
    func headings() throws {
        let html = """
            <html><title>Egg rice | Blog</title><body><p>My story</p><h2>Ingredients</h2><ul><li>2 eggs</li><li>300 g rice</li></ul>
            <h2>Method</h2><ol><li>Beat the eggs with a little salt.</li><li>Fry the rice, then add the eggs and toss.</li></ol><p>Share</p><p>Tweet</p><p>Pin</p>
            <p>You may also like these other wonderful recipes.</p></body></html>
            """
        let recipe = try #require(RecipePageReader.recipe(html: html, url: url))
        #expect(recipe.title == "Egg rice")
        #expect(recipe.ingredients == ["2 eggs", "300 g rice"])
        #expect(recipe.steps == ["Beat the eggs with a little salt.", "Fry the rice, then add the eggs and toss."])
    }

    @Test("a page without a written recipe says so instead of inventing one")
    func none() {
        #expect(RecipePageReader.recipe(html: "<h1>Watch my mapo tofu video</h1>", url: url) == nil)
        #expect(RecipePageReader.recipe(html: page("{\"@type\":\"Recipe\",\"name\":\"X\",\"recipeIngredient\":[\"1 egg\"]}"), url: url) == nil)
    }

    @Test("only web links are opened")
    func scheme() async {
        await #expect(throws: RecipePageError.notOpened) {
            try await RecipePageReader().recipe(from: URL(string: "file:///etc/hosts")!)  // test-only force unwrap
        }
    }
}
