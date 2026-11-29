import Testing
@testable import RecipeAI

@Suite("RecipeAI skeleton")
struct RecipeAISmokeTests {
    @Test("module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
