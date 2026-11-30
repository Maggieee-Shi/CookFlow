import CookFlowCore
import CoreGraphics
import CoreText
import Foundation
import FoundationModels
import Testing
@testable import RecipeAI

private func step(_ text: String, _ minutes: Int, hands: Int = 0, _ equipment: GeneratedEquipment = .none, continues: Bool = false, after: [Int] = [], wait: Int = 0) -> GeneratedStep {
    GeneratedStep(text: text, minutes: minutes, handsOnMinutes: hands, equipment: equipment, continuesFromPreviousStep: continues, after: after, canWaitMinutes: wait)
}

private func ingredient(_ name: String, _ emoji: String = "🧄", _ q: Double = 1, _ unit: String = "", _ aisle: GeneratedAisle = .other, optional: Bool = false) -> GeneratedIngredient {
    GeneratedIngredient(name: name, emoji: emoji, quantity: q, unit: unit, aisle: aisle, optional: optional)
}

@Suite("Draft mapping")
struct RecipeDraftMapperTests {
    @Test("a generated recipe becomes a reviewable draft")
    func mapsWholeRecipe() {
        let generated = GeneratedRecipe(
            title: "  Red-braised pork belly ", emoji: "🐷", servings: 4,
            ingredients: [ingredient("Pork belly", "🥩", 600, "g", .meat), ingredient("Star anise", "⭐", 2, "", .pantry, optional: true)],
            steps: [step("Cut the pork.", 15, hands: 15), step("Sear it.", 8, hands: 8, .burner, after: [1]), step("Simmer.", 45, hands: 2, .burner, after: [2], wait: 20)],
            allergens: ["Soy", "wheat", "soy", "none"]
        )
        let draft = RecipeDraftMapper.draft(from: generated, source: .photo)
        #expect(draft.title == "Red-braised pork belly")
        #expect(draft.emoji == "🐷")
        #expect(draft.servings == 4)
        #expect(draft.isAIDraft)
        #expect(draft.source == .photo)
        #expect(draft.allergens == ["soy", "wheat"])
        #expect(draft.ingredients.map(\.name) == ["Pork belly", "Star anise"])
        #expect(draft.ingredients[0].unit == "g")
        #expect(draft.ingredients[0].category == .meat)
        #expect(draft.ingredients[1].unit == nil)
        #expect(draft.ingredients[1].isOptional)
        #expect(draft.steps.map(\.equipment) == [nil, .burner, .burner])
        #expect(draft.steps[1].dependsOn == [draft.steps[0].id])
        #expect(draft.steps[2].dependsOn == [draft.steps[1].id])
        #expect(draft.steps[2].canHoldMin == 20)
    }

    @Test("hands-on time never exceeds the step, and minutes stay in range")
    func clampsTiming() {
        let steps = RecipeDraftMapper.mapSteps([step("A", 5, hands: 30), step("B", 0, hands: -4), step("C", 9_999)])
        #expect(steps[0].activeMin == 5)
        #expect(steps[1].durationMin == 1)
        #expect(steps[1].activeMin == 0)
        #expect(steps[2].durationMin == 600)
    }

    @Test("only earlier steps can be waited on, so there are no loops or dangling links")
    func onlyEarlierDependencies() {
        let steps = RecipeDraftMapper.mapSteps([step("A", 5, after: [1, 2]), step("B", 5, after: [1, 1, 3, 0, -2]), step("C", 5, after: [2, 1])])
        #expect(steps[0].dependsOn.isEmpty)
        #expect(steps[1].dependsOn == [steps[0].id])
        #expect(steps[2].dependsOn == [steps[0].id, steps[1].id])
    }

    @Test("a step that continues from the previous one waits for it, plus any others it names")
    func continuesFromPrevious() {
        let steps = RecipeDraftMapper.mapSteps([
            step("Wash", 5, continues: true), step("Mince", 1), step("Fry garlic", 1, continues: true, after: [1]), step("Add greens", 3, continues: true, after: [1]),
        ])
        #expect(steps[0].dependsOn.isEmpty)
        #expect(steps[1].dependsOn.isEmpty)
        #expect(steps[2].dependsOn == [steps[0].id, steps[1].id])
        #expect(steps[3].dependsOn == [steps[0].id, steps[2].id])
    }

    @Test("blank steps and ingredients are dropped; step numbers follow the kept steps")
    func dropsBlanks() {
        let generated = GeneratedRecipe(
            title: "X", emoji: "no emoji here", servings: 99,
            ingredients: [ingredient("  "), ingredient("Salt", "", 0, "pinch")],
            steps: [step("A", 5), step("   ", 5), step("B", 5, after: [1])], allergens: []
        )
        let draft = RecipeDraftMapper.draft(from: generated, source: .text)
        #expect(draft.emoji == RecipeCover.fallbackEmoji)
        #expect(draft.servings == 24)
        #expect(draft.ingredients.map(\.name) == ["Salt"])
        #expect(draft.ingredients[0].emoji == "")
        #expect(draft.steps.map(\.text) == ["A", "B"])
        #expect(draft.steps[1].dependsOn == [draft.steps[0].id])
    }

    @Test("seconds copied as minutes are fixed", arguments: [
        (30, "Stir-fry the garlic for 30 seconds.", 1), (90, "Blanch 90 secs", 2), (5, "Fry for 30 seconds, then rest 5 minutes", 5), (8, "Sear the pork", 8),
    ])
    func seconds(minutes: Int, text: String, expected: Int) {
        #expect(RecipeDraftMapper.fixSeconds(minutes, text: text) == expected)
    }

    @Test("bad quantities become zero")
    func quantities() {
        #expect(RecipeDraftMapper.mapIngredient(ingredient("A", "", -3))?.quantity == 0)
        #expect(RecipeDraftMapper.mapIngredient(ingredient("A", "", .nan))?.quantity == 0)
    }

    @Test("every aisle and equipment choice maps across")
    func enums() {
        let aisles: [GeneratedAisle] = [.produce, .meat, .dairy, .pantry, .frozen, .other]
        #expect(aisles.map(RecipeDraftMapper.aisle) == [.produce, .meat, .dairy, .pantry, .frozen, .other])
        let gear: [GeneratedEquipment] = [.none, .burner, .oven, .riceCooker, .steamer, .wok, .microwave]
        #expect(gear.map(RecipeDraftMapper.equipment) == [nil, .burner, .oven, .riceCooker, .steamer, .wok, .microwave])
    }

    @Test("the first emoji is kept, text around it ignored", arguments: [("🐷", "🐷"), ("pig 🐷 face", "🐷"), ("🍚🥢", "🍚"), ("rice", nil as String?)])
    func emoji(text: String, expected: String?) {
        #expect(RecipeDraftMapper.firstEmoji(text) == expected)
    }

    @Test("the result always saves and plans: steps validate cleanly")
    func validDraft() {
        let draft = RecipeDraftMapper.draft(from: GeneratedRecipe(
            title: "Loop?", emoji: "🍲", servings: 2, ingredients: [],
            steps: [step("A", 5, after: [2]), step("B", 5, hands: 9, after: [1, 2])], allergens: []
        ), source: .text)
        #expect(draft.steps.allSatisfy { $0.activeMin <= $0.durationMin && $0.durationMin >= 1 })
        #expect(draft.steps[0].dependsOn.isEmpty)
    }
}

@Suite("Prompts")
struct PromptTests {
    @Test("long text is cut to fit the on-device context")
    func clip() {
        let long = String(repeating: "a", count: 10_000)
        #expect(OnDeviceRecipeGenerator.clip(long).count == OnDeviceRecipeGenerator.maxInputCharacters)
        #expect(OnDeviceRecipeGenerator.clip("short") == "short")
    }

    @Test("the photo prompt includes the cook's note only when there is one")
    func photoPrompt() {
        #expect(OnDeviceRecipeGenerator.photoPrompt(note: "").contains("photo"))
        #expect(!OnDeviceRecipeGenerator.photoPrompt(note: "").contains("note"))
        #expect(OnDeviceRecipeGenerator.photoPrompt(note: "spicy").contains("spicy"))
    }

    @Test("the text prompt carries the text")
    func textPrompt() {
        #expect(OnDeviceRecipeGenerator.textPrompt("Mapo tofu").hasSuffix("Mapo tofu"))
    }
}

@Suite("Mock generator")
struct MockRecipeGeneratorTests {
    @Test("returns its canned draft")
    func returnsDraft() async throws {
        let mock = MockRecipeGenerator()
        #expect(try await mock.recipe(fromText: "pork").title == "Red-braised pork belly")
        #expect(try await mock.recipe(from: nil, note: nil).isAIDraft)
    }

    @Test("reports unavailability, missing photo support and empty input")
    func errors() async {
        await #expect(throws: RecipeAIError.unavailable) { try await MockRecipeGenerator(isAvailable: false).recipe(fromText: "x") }
        await #expect(throws: RecipeAIError.photosUnsupported) { try await MockRecipeGenerator(supportsPhotos: false).recipe(from: nil, note: nil) }
        await #expect(throws: RecipeAIError.nothingToDraft) { try await MockRecipeGenerator().recipe(fromText: "  ") }
        await #expect(throws: RecipeAIError.generationFailed("nope")) {
            try await MockRecipeGenerator(result: .failure(.generationFailed("nope"))).recipe(fromText: "x")
        }
    }

    @Test("the sample draft is valid: it plans in the scheduler's rules")
    func sample() {
        let draft = MockRecipeGenerator.sampleDraft
        #expect(draft.steps.count == 3)
        #expect(draft.steps[2].dependsOn == [draft.steps[1].id])
        #expect(draft.allergens == ["soy", "wheat"])
    }

    @Test("errors read well")
    func messages() {
        #expect(RecipeAIError.unavailable.errorDescription?.contains("Apple Intelligence") == true)
        #expect(RecipeAIError.generationFailed("too long").errorDescription?.hasSuffix("too long") == true)
    }
}

@Suite("Text recognition")
struct TextRecognizerTests {
    /// A white image with black text, like a photographed menu.
    private func image(of text: String) throws -> CGImage {
        let width = 800, height = 200
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 56, nil)
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        context.textPosition = CGPoint(x: 40, y: 80)
        CTLineDraw(line, context)
        return try #require(context.makeImage())
    }

    // GitHub's virtual Macs have no Neural Engine, so Vision's text model can't load there.
    @Test("reads printed menu text from an image", .enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
    func readsText() async throws {
        let text = try await TextRecognizer.text(in: image(of: "Mapo Tofu 18"))
        #expect(text.localizedCaseInsensitiveContains("mapo tofu"))
    }
}

@Suite("On-device model (runs only where Apple Intelligence is available)")
struct LiveModelTests {
    @Test("text becomes a usable draft", .enabled(if: OnDeviceRecipeGenerator().isAvailable), .timeLimit(.minutes(2)))
    func textToDraft() async throws {
        let draft = try await OnDeviceRecipeGenerator().recipe(fromText: """
            Garlic bok choy: wash and halve 400 g bok choy, mince 3 cloves garlic. \
            Stir-fry the garlic in a wok for 30 seconds, add the bok choy and 1 tbsp oyster sauce, cook 3 minutes.
            """)
        print("LIVE DRAFT:", draft.emoji, draft.title, "serves", draft.servings, "allergens", draft.allergens)
        for i in draft.ingredients { print("  ing:", i.emoji, i.name, i.amountText, i.category) }
        for (n, st) in draft.steps.enumerated() { print("  step \(n + 1):", st.text, "|", st.durationMin, "min,", st.activeMin, "hands-on,", st.equipment?.displayName ?? "-", "after", st.dependsOn.compactMap { d in draft.steps.firstIndex { $0.id == d }.map { $0 + 1 } }) }
        #expect(!draft.title.isEmpty)
        #expect(!draft.ingredients.isEmpty)
        #expect(!draft.steps.isEmpty)
        #expect(draft.isAIDraft)
        #expect(draft.steps.allSatisfy { $0.activeMin <= $0.durationMin })
    }
}
