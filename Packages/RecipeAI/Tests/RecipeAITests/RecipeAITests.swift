import CookFlowCore
import CoreGraphics
import CoreText
import Foundation
import FoundationModels
import Testing
@testable import RecipeAI

private func timing(_ number: Int, _ minutes: Int, hands: Int = 0, _ equipment: GeneratedEquipment = .none, continues: Bool = false, after: [Int] = [], wait: Int = 0) -> GeneratedTiming {
    GeneratedTiming(number: number, minutes: minutes, handsOnMinutes: hands, equipment: equipment, continuesFromPreviousStep: continues, after: after, canWaitMinutes: wait)
}

private func step(_ text: String, done: String = "", why: String = "", quick: String = "") -> GeneratedStep {
    GeneratedStep(text: text, doneWhen: done, why: why, quickVersion: quick)
}

private func ingredient(_ name: String, _ emoji: String = "🧄", _ q: Double = 1, _ unit: String = "", _ aisle: GeneratedAisle = .other, optional: Bool = false) -> GeneratedIngredient {
    GeneratedIngredient(name: name, emoji: emoji, quantity: q, unit: unit, aisle: aisle, optional: optional)
}

@Suite("Draft mapping")
struct RecipeDraftMapperTests {
    private func dish(_ ingredients: [(GeneratedIngredient, IngredientUse)], title: String = "X", emoji: String = "🍲", servings: Int = 2, allergens: [String] = []) -> GeneratedDish {
        GeneratedDish(title: title, emoji: emoji, servings: servings, ingredients: ingredients.map { GeneratedDishIngredient(item: $0.0, use: $0.1) }, allergens: allergens)
    }

    @Test("a written recipe becomes a reviewable draft, timed by the outline")
    func mapsWholeRecipe() {
        let what = dish([(ingredient("Pork belly", "🥩", 600, "g", .meat), .main), (ingredient("Star anise", "⭐", 2, "", .pantry, optional: true), .spice), (ingredient("  "), .main)],
                        title: "  Red-braised pork belly ", emoji: "🐷", servings: 40, allergens: ["Soy", "wheat", "soy", "none"])
        let stages = [
            Stage(brief: "a", done: "", why: "dry browns", minutes: 600, hands: 5, quick: "b"),
            Stage(brief: "a", done: "", minutes: 8, hands: 8),
            Stage(brief: "a", done: "", why: "x", minutes: 8, hands: 8, alongside: true),
            Stage(brief: "a", done: "", minutes: 75, hands: 2, gear: .burner, canWait: 20),
        ]
        let draft = RecipeDraftMapper.draft(from: what, steps: [
            step("Salt it.", done: " dry ", why: "dry browns", quick: "45 minutes will do"), step("Cut.", why: "made up", quick: "made up"), step("Mix."), step("Simmer 90 minutes."),
        ], stages: stages, source: .photo)
        #expect(draft.title == "Red-braised pork belly")
        #expect(draft.servings == 24)
        #expect(draft.isAIDraft && draft.source == .photo)
        #expect(draft.allergens == ["soy", "wheat"])
        #expect(draft.ingredients.map(\.name) == ["Pork belly", "Star anise"])
        #expect(draft.ingredients[1].unit == nil && draft.ingredients[1].isOptional)
        let s = draft.steps
        #expect(s[0].isAhead && s[0].quickText == "45 minutes will do" && s[0].doneWhen == "dry" && s[0].why == "dry browns")
        #expect(!s[1].isAhead && s[1].quickText.isEmpty && s[1].why.isEmpty)
        #expect(s[1].dependsOn == [s[0].id])
        #expect(s[2].dependsOn == [s[0].id])
        #expect(s[3].dependsOn == [s[1].id, s[2].id])
        #expect(s[3].durationMin == 90 && s[3].activeMin == 2 && s[3].canHoldMin == 20)
    }

    @Test("an author's words are never changed")
    func authorsWords() {
        let source = SourceRecipe(title: "Nana's stew", servings: 4, ingredients: ["600 g beef", "2 onions"], steps: ["Brown the beef, love.", "Simmer for 2 hours."],
                                  url: URL(string: "https://example.com/stew"), siteName: "Example")
        let list = GeneratedIngredientList(dishEmoji: "🍲", ingredients: [ingredient("Beef", "🥩", 600, "g", .meat)], allergens: ["none"])
        let draft = RecipeDraftMapper.draft(from: source, ingredients: list, timings: [timing(1, 8, hands: 8, .burner)])
        #expect(draft.steps.map(\.text) == source.steps)
        #expect(draft.steps[0].equipment == .burner)
        #expect(draft.steps[1].durationMin == 120 && draft.steps[1].dependsOn == [draft.steps[0].id])
        // The model lost a line, so the plain reading of all of them is kept.
        #expect(draft.ingredients.count == 2)
        #expect(draft.source == .link && draft.sourceName == "Example" && draft.sourceURL == "https://example.com/stew" && draft.servings == 4)
    }

    @Test("units are in the language of the ingredient")
    func units() {
        let unit = { (name: String, unit: String) in RecipeDraftMapper.mapIngredient(ingredient(name, "", 1, unit, .pantry))?.unit }
        #expect(unit("生抽", "Tablespoons") == "大勺" && unit("鸡蛋", "pieces") == "个" && unit("牛肉", "g") == "g" && unit("盐", "") == nil)
        #expect(unit("Soy sauce", "tablespoons") == "tablespoons")
    }

    @Test("hands-on time never exceeds the step, and minutes stay in range")
    func clampsTiming() {
        let steps = RecipeDraftMapper.mapSteps(["A", "B", "C"], timings: [timing(1, 5, hands: 30), timing(2, 0, hands: -4), timing(3, 9_999)])
        #expect(steps[0].activeMin == 5)
        #expect(steps[1].durationMin == 1 && steps[1].activeMin == 0)
        #expect(steps[2].durationMin == 1440)
    }

    @Test("an overnight wait and the steps before it are ahead; a slow oven isn't")
    func aheadSteps() {
        let steps = RecipeDraftMapper.mapSteps(["Mix", "Marinate overnight", "Slow roast"], timings: [timing(1, 5, hands: 5), timing(2, 600, continues: true), timing(3, 300, .oven, continues: true)])
        #expect(steps.map(\.isAhead) == [true, true, false])
        #expect(!RecipeDraftMapper.mapSteps(["Chill overnight"], timings: [timing(1, 600)])[0].isAhead)
    }

    @Test("only earlier steps can be waited on, so there are no loops or dangling links")
    func onlyEarlierDependencies() {
        let steps = RecipeDraftMapper.mapSteps(["A", " ", "B", "C"], timings: [timing(1, 5, after: [1, 3]), timing(3, 5, after: [1, 1, 2, 4, 0, -2]), timing(4, 5, continues: true, after: [1])])
        #expect(steps.map(\.text) == ["A", "B", "C"])
        #expect(steps[0].dependsOn.isEmpty)
        #expect(steps[1].dependsOn == [steps[0].id])
        #expect(steps[2].dependsOn == [steps[0].id, steps[1].id])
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
}

@Suite("Outlines")
struct TechniqueTests {
    @Test("every kind of dish has a complete, plannable outline", arguments: Technique.allCases)
    func complete(technique: Technique) {
        for main in MainIngredient.allCases {
            let stages = technique.outline(main: main)
            #expect(stages.count >= 3)
            #expect(stages.allSatisfy { !$0.brief.isEmpty && !$0.done.isEmpty && $0.hands <= $0.minutes && $0.minutes >= 1 })
            #expect(stages.first?.alongside == false)
            #expect(stages.dropFirst().allSatisfy { !$0.isAhead })
            for slot in stages.flatMap({ $0.brief.matches(of: /\[([^\]]+)\]/).map(\.output.1) }) {
                #expect(slot.split(separator: "+").allSatisfy { IngredientUse(rawValue: String($0)) != nil }, "unknown slot \(slot)")
            }
        }
    }

    @Test("steak is dried overnight, wiped, seared hot, rested and sliced")
    func steak() {
        let text = Technique.searedOrGrilledMeat.outline(main: .beefOrLamb).map(\.brief).joined(separator: " ")
        for part in ["paper towels", "overnight", "Wipe", "on high", "Rest", "against the grain"] { #expect(text.contains(part)) }
    }

    @Test("poultry is always cooked to 74 C", arguments: [Technique.searedOrGrilledMeat, .roast, .deepFried])
    func safePoultry(technique: Technique) {
        #expect(technique.outline(main: .poultry).contains { $0.done.contains("74 C") })
    }

    @Test("slots take the dish's own ingredients; a step about nothing in the dish is dropped")
    func fills() throws {
        let list = [
            GeneratedDishIngredient(item: ingredient("Ribeye", "", 450, "g"), use: .main),
            GeneratedDishIngredient(item: ingredient("lime", "", 1), use: .dip), GeneratedDishIngredient(item: ingredient("salt", "", 0), use: .dip),
        ]
        let filled = Technique.searedOrGrilledMeat.outline(main: .beefOrLamb).compactMap { $0.filled(with: list) }
        #expect(!filled.contains { $0.brief.contains("marinade") || $0.brief.contains("[") })
        #expect(filled.contains { $0.brief.contains("mix 1 lime, salt") })
        #expect(filled[0].brief.contains("Pat Ribeye dry") && filled[0].quick.contains("Ribeye"))
    }

    @Test("tools, repeats and odd units are cleaned from the list")
    func tidy() {
        let list = [ingredient("Beef"), ingredient("beef "), ingredient("paper towels"), ingredient("heavy pan"), ingredient("Pancetta", "", 100, "g"), ingredient("egg", "", 2, "cloves"), ingredient("Garlic", "", 2, "cloves")]
            .map { GeneratedDishIngredient(item: $0, use: .main) }
        let result = OnDeviceRecipeGenerator.tidy(list).map(\.item)
        #expect(result.map(\.name) == ["Beef", "Pancetta", "egg", "Garlic"])
        #expect(result[2].unit == "" && result[3].unit == "cloves")
    }

    @Test("times are read in the app's languages", arguments: [
        ("Simmer 45 minutes", 45), ("腌30分钟", 30), ("冷蔵庫で2時間", 120), ("Nướng 20 phút", 20), ("Hornea 1 hora", 60), ("20 bis 25 Minuten", 25), ("Mijoter 2 heures", 120), ("30분", 30), ("Fry until golden", nil as Int?),
    ])
    func stepTimes(text: String, minutes: Int?) {
        #expect(StepTimeReader.minutes(in: text) == minutes)
    }

    @Test("a guess that contradicts the step gives way")
    func reconcile() {
        #expect(StepTimeReader.reconcile(guess: 5, said: 45) == 45)
        #expect(StepTimeReader.reconcile(guess: 200, said: 10) == 10)
        #expect(StepTimeReader.reconcile(guess: 12, said: 10) == 12)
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

    @Test("the dish prompt carries the dish and the language")
    func dishPrompt() {
        let prompt = OnDeviceRecipeGenerator.dishPrompt("Mapo tofu", language: "Korean")
        #expect(prompt.hasSuffix("Mapo tofu") && prompt.contains("Korean"))
    }

    @Test("a name the safety filter takes literally is reworded for the model")
    func harmless() {
        #expect(!OnDeviceRecipeGenerator.harmless("Crying Tiger steak").localizedCaseInsensitiveContains("crying"))
        #expect(OnDeviceRecipeGenerator.harmless("Mapo tofu") == "Mapo tofu")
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

    @Test("crying tiger is written, with drying ahead and resting", .enabled(if: OnDeviceRecipeGenerator().isAvailable), .timeLimit(.minutes(2)))
    func cryingTiger() async throws {
        let draft = try await OnDeviceRecipeGenerator().recipe(fromText: "Crying tiger steak")
        #expect(draft.title == "Crying tiger steak")
        #expect(draft.source == .ai)
        #expect(draft.steps.first?.isAhead == true)
        #expect(draft.steps.count >= 5)
    }
}
