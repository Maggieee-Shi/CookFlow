import Testing
@testable import Scheduler

@Suite("Scheduler skeleton")
struct SchedulerSmokeTests {
    @Test("module builds and links")
    func moduleLinks() {
        #expect(Bool(true))
    }
}
