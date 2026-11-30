import Testing
@testable import CookFlowCore

@Suite("Plain-text recipe parser")
struct PlainTextRecipeParserTests {
    let pasted = """
        Hong shao rou
        Ingredients
        600 g pork belly
        3 tbsp soy sauce
        - 30g rock sugar
        2 star anise (optional)
        Method
        1. Cut the pork into cubes.
        2. Sear the pork in a pan for 8 minutes.
        3) Add water and simmer for 45 minutes.
        """

    @Test("title, ingredients and steps come out of a typical recipe")
    func typical() {
        let draft = PlainTextRecipeParser.parse(pasted)
        #expect(draft.title == "Hong shao rou")
        #expect(draft.isAIDraft)
        #expect(draft.ingredients.map(\.name) == ["Pork belly", "Soy sauce", "Rock sugar", "Star anise"])
        #expect(draft.ingredients.map(\.quantity) == [600, 3, 30, 2])
        #expect(draft.ingredients.map(\.unit) == ["g", "tbsp", "g", nil])
        #expect(draft.ingredients[3].isOptional)
        #expect(draft.steps.map(\.text) == ["Cut the pork into cubes.", "Sear the pork in a pan for 8 minutes.", "Add water and simmer for 45 minutes."])
    }

    @Test("steps get times, hands-on guesses, equipment and run in order")
    func stepDetails() {
        let steps = PlainTextRecipeParser.parse(pasted).steps
        #expect(steps.map(\.durationMin) == [5, 8, 45])
        #expect(steps.map(\.activeMin) == [5, 8, 2])
        #expect(steps.map(\.equipment) == [nil, .burner, .burner])
        #expect(steps[0].dependsOn.isEmpty)
        #expect(steps[1].dependsOn == [steps[0].id])
        #expect(steps[2].dependsOn == [steps[1].id])
    }

    @Test("without headers, amounts mark ingredients and other lines are steps")
    func noHeaders() {
        let draft = PlainTextRecipeParser.parse("""
            Garlic greens
            400 g bok choy
            3 cloves garlic
            Stir-fry the garlic, then the greens, about 3 min.
            """)
        #expect(draft.ingredients.map(\.name) == ["Bok choy", "Garlic"])
        #expect(draft.ingredients[1].unit == "cloves")
        #expect(draft.steps.count == 1)
        #expect(draft.steps[0].durationMin == 3)
        #expect(draft.steps[0].equipment == .wok)
    }

    @Test("time phrases are read", arguments: [
        ("simmer 1 hour", 60), ("bake for 20-25 minutes", 25), ("rest 10 mins", 10), ("chop the onion", nil as Int?),
    ])
    func minutes(text: String, expected: Int?) {
        #expect(PlainTextRecipeParser.minutesMentioned(in: text) == expected)
    }

    @Test("numbered step styles are recognised", arguments: [("1. Cut", "Cut"), ("2) Sear", "Sear"), ("Step 3: Simmer", "Simmer"), ("Cut the pork", nil as String?)])
    func numbering(line: String, expected: String?) {
        #expect(PlainTextRecipeParser.stripStepNumber(line) == expected)
    }

    @Test("empty text gives an empty draft")
    func empty() {
        let draft = PlainTextRecipeParser.parse("  \n ")
        #expect(draft.title.isEmpty)
        #expect(draft.steps.isEmpty)
    }
}
