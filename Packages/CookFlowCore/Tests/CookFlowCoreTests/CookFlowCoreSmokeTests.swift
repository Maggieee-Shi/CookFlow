import Testing
@testable import CookFlowCore

@Suite("CookFlowCore skeleton")
struct CookFlowCoreSmokeTests {
    @Test("module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
