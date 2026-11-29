import Testing
@testable import Shopping

@Suite("Shopping skeleton")
struct ShoppingSmokeTests {
    @Test("module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
