import Testing
@testable import CookFlowCore

@Suite("Ingredient lines as websites write them")
struct WebIngredientLineTests {
    @Test("spelled-out units, ranges and brackets", arguments: [
        ("1½ lbs. (700 grams) chicken boneless ((Preferably thighs, or breasts))", 1.5, "lb", "Chicken boneless"),
        ("½ cup (120 ml) Greek yogurt ((hung curd))", 0.5, "cup", "Greek yogurt"),
        ("½ to 1 teaspoon Kashmiri red chili powder ((use less for low heat))", 1, "tsp", "Kashmiri red chili powder"),
        ("1 teaspoon garam masala", 1, "tsp", "Garam masala"),
        ("2 Tablespoons of olive oil", 2, "tbsp", "Olive oil"),
        ("2-3 cloves garlic, minced", 3, "cloves", "Garlic, minced"),
        ("1 1/2 cups water", 1.5, "cups", "Water"),
        ("8 ounces spaghetti", 8, "oz", "Spaghetti"),
        ("600g pork belly", 600, "g", "Pork belly"),
    ])
    func line(text: String, quantity: Double, unit: String, name: String) {
        let one = PlainTextRecipeParser.ingredient(text)
        #expect(one.quantity == quantity)
        #expect(one.unit == unit)
        #expect(one.name == name)
    }

    @Test("no unit, no amount, and an unclosed bracket")
    func plain() {
        #expect(PlainTextRecipeParser.ingredient("3 large eggs").name == "Large eggs")
        #expect(PlainTextRecipeParser.ingredient("Salt to taste").quantity == 0)
        #expect(PlainTextRecipeParser.ingredient("1 onion (red").name == "Onion (red")
        #expect(PlainTextRecipeParser.ingredient("1 tsp sugar (optional)").isOptional)
    }

    @Test("an overnight marinade is done ahead, not cooked tonight")
    func overnight() {
        let draft = PlainTextRecipeParser.draft(from: SourceRecipe(title: "X", ingredients: ["1 chicken"], steps: ["Mix the marinade.", "Coat the chicken and marinate overnight.", "Grill 10 minutes."]))
        #expect(draft.steps.map(\.isAhead) == [true, true, false])
        #expect(draft.steps[1].durationMin == 480)
        // As a real page puts it.
        let chilled = PlainTextRecipeParser.step("Mix well. Cover with a cling wrap and refrigerate for minimum of 8 hours and up to 48 hours.", after: nil)
        #expect(chilled.durationMin == 480 && chilled.activeMin == 2 && chilled.equipment == nil)
    }

    @Test("cookware is matched by whole words")
    func cookware() {
        #expect(PlainTextRecipeParser.equipment(for: "peel the potatoes") == nil)
        #expect(PlainTextRecipeParser.equipment(for: "heat a skillet") == .burner)
        #expect(PlainTextRecipeParser.equipment(for: "simmering in the saucepan") == .burner)
    }
}

@Suite("Chinese ingredient lines")
struct ChineseIngredientLineTests {
    @Test("the amount comes after the name, before it, or not at all", arguments: [
        ("火锅牛肉片 300g", "火锅牛肉片", 300.0, "g"), ("牛肉300克", "牛肉", 300, "g"), ("[腌料]米酒 1大匙", "米酒", 1, "大匙"), ("[腌料]蛋白 1/2个", "蛋白", 0.5, nil),
        ("番茄醬：2大匙", "番茄醬", 2, "大匙"), ("番茄：1個(喜歡可多加)", "番茄", 1, nil), ("糖 1/3 茶匙", "糖", 1.0 / 3, "茶匙"), ("蒜頭 3-4瓣", "蒜頭", 4, "瓣"),
        ("姜丝 适量", "姜丝", 0, nil), ("300克牛肉", "牛肉", 300, "g"), ("2个鸡蛋", "鸡蛋", 2, nil), ("葱两根", "葱", 2, "根"), ("水 200毫升", "水", 200, "ml"), ("生抽 1.5茶匙", "生抽", 1.5, "茶匙"),
    ] as [(String, String, Double, String?)])
    func line(text: String, name: String, quantity: Double, unit: String?) {
        let one = PlainTextRecipeParser.ingredient(text)
        #expect(one.name == name && one.unit == unit && abs(one.quantity - quantity) < 0.001, "\(one)")
    }

    @Test("names that only look like amounts stay whole", arguments: ["盐", "三文鱼", "五花肉", "八角"])
    func names(text: String) {
        let one = PlainTextRecipeParser.ingredient(text)
        #expect(one.name == text && one.quantity == 0)
    }
}

@Suite("Chinese steps")
struct ChineseStepTests {
    @Test("times come from the words", arguments: [
        ("牛肉用[腌料]腌约10分钟。", 10, 2), ("加入葱段拌炒至断生即完成", 3, 3), ("小火炖1小时，再焖10分钟。", 70, 2), ("洋葱切丝，葱切段。", 5, 5), ("冷藏隔夜。", 480, 2), ("翻炒2-3分钟。", 3, 3),
    ])
    func times(text: String, minutes: Int, hands: Int) {
        let step = PlainTextRecipeParser.step(text, after: nil)
        #expect(step.durationMin == minutes && step.activeMin == hands)
    }
}
