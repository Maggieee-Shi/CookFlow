import Foundation
import Testing
@testable import CookFlowCore

@Suite("EquipmentKind")
struct EquipmentKindTests {
    @Test("covers the six kinds in the data model")
    func allKinds() {
        #expect(EquipmentKind.allCases == [.burner, .oven, .riceCooker, .steamer, .wok, .microwave])
    }

    @Test("round-trips through Codable by raw value")
    func codable() throws {
        let data = try JSONEncoder().encode([EquipmentKind.riceCooker])
        #expect(String(decoding: data, as: UTF8.self) == #"["riceCooker"]"#)
        #expect(try JSONDecoder().decode([EquipmentKind].self, from: data) == [.riceCooker])
    }
}
