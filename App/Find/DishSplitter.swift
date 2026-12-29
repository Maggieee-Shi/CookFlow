import CookFlowCore
import Foundation

/// Tells one dish from several: "葱爆牛肉和胡萝卜炒肉" is two, "番茄和鸡蛋炒饭" and "mac and
/// cheese" are one.
struct DishSplitter {
    /// Names known to be one dish.
    var isKnown: (String) -> Bool = { name in
        StarterLibrary.shared.dishes.contains { $0.names.values.contains { DishName.likeness(name, $0) >= 0.95 } }
    }
    var isIngredient: (String) -> Bool = { IngredientVocabulary.shared.find($0) != nil }

    func dishes(in sentence: String) -> [String] {
        // Commas and "also" always separate dishes.
        sentence.split(separator: Self.sure).flatMap { part -> [String] in
            let whole = DishName.dish(in: String(part))
            return whole.isEmpty ? [] : split(whole)
        }.reduce(into: []) { all, dish in
            if !all.contains(where: { DishName.key($0) == DishName.key(dish) }) { all.append(dish) }
        }
    }

    /// "和" and "and" can also join ingredients, so both sides must be dishes by themselves.
    private func split(_ text: String) -> [String] {
        guard !isKnown(text) else { return [text] }
        for match in text.matches(of: Self.maybe) {
            let left = String(text[..<match.range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = DishName.dish(in: String(text[match.range.upperBound...]))
            // What comes "with" a dish belongs to it: "pasta with tomatoes and garlic butter".
            guard left.firstMatch(of: /\bwith\b/.ignoresCase()) == nil else { continue }
            let rest = split(right)
            if isDish(left), rest.allSatisfy(isDish) { return [left] + rest }
            // "Garlic shrimp" could be two ingredients, but not next to "beef stew".
            if isCooked(left), rest.allSatisfy({ isDish($0) || $0.contains(" ") && !$0.lowercased().hasSuffix("rice") && !$0.lowercased().hasSuffix("beans") }) { return [left] + rest }
        }
        return [text]
    }

    private func isDish(_ text: String) -> Bool {
        if isKnown(text) { return true }
        if DishName.isCompact(text) {
            let key = DishName.key(text)
            // "西红柿炒鸡蛋" and "糖醋排骨" end in an ingredient, but say what is done to it.
            if key.count >= 3, key.contains(Self.style), !key.contains(/[酱醬油粉料汁醋]$/) { return true }
            return !isIngredient(text) && (key.count >= 3 || key.count == 2 && key.contains(Self.cooked))
        }
        let words = text.split(separator: " ").map(String.init)
        // "Pizza" is a dish; "rice" alone is what goes with one ("red beans and rice").
        if words.count == 1 { return text.lowercased().wholeMatch(of: Self.oneWordDishes) != nil }
        return !isIngredient(text) && !words.allSatisfy(isIngredient)
    }

    private func isCooked(_ text: String) -> Bool {
        text.contains(" ") && text.firstMatch(of: /\b(?:soup|salad|curry|stew|stir.?fry|roast|roasted|fried|grilled|braised|steamed|baked|pie|noodles|pasta|chops|steak)\b/.ignoresCase()) != nil
    }

    private static var sure: Regex<Substring> { /\s*(?:[,，、;；\n+]|还有|還有|以及|\band also\b|\bplus\b)\s*(?:and\s+)?/.ignoresCase() }
    private static var maybe: Regex<Substring> { /\s*[和跟与與]\s*|\s+(?:and|&)\s+/.ignoresCase() }
    /// How a dish was cooked, or what it was made into.
    private static var cooked: Regex<Substring> { /[炒爆烧燒煮蒸煎炸拌焖燜炖燉烤煲涮卤滷腌醃溜熘扒焗汤湯饭飯面麵粥饼餅羹锅鍋丁丝絲粉]/ }
    /// Ways of cooking and flavours that make a dish of what follows or comes before.
    private static var style: Regex<Substring> {
        /[炒爆烧炖焖煎炸烤煸烩煨溜熘卤焗]|清蒸|粉蒸|水煮|白灼|白切|凉拌|糖醋|宫保|鱼香|麻辣|香辣|酸辣|蒜蓉|蒜香|葱油|干锅|可乐|啤酒|椒盐|剁椒|手撕|孜然|咖喱|黑椒|三杯|酱香|柠檬|口水|京酱|豉汁|回锅|拍黄瓜/
    }
    private static var oneWordDishes: Regex<Substring> {
        /tacos?|burgers?|risotto|dumplings|pizza|lasagn[ae]|ramen|omelette|carbonara|ratatouille|paella|goulash|chili|meatballs|pancakes|pho/
    }
}
