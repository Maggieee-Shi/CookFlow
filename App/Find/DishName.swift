import Foundation

/// Compares dish names as people type and say them, in any of the app's languages.
enum DishName {
    /// Lower case, without accents or punctuation, and simplified Chinese, so "Phở bò"
    /// is "pho bo" and "雞肉炒飯" is "鸡肉炒饭". Chinese, Japanese and Korean lose their spaces.
    static func key(_ name: String) -> String {
        var text = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).replacingOccurrences(of: "đ", with: "d")
        text = text.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? text
        let words = text.split { !($0.isLetter || $0.isNumber) }
        return words.joined(separator: isCompact(text) ? "" : " ")
    }

    /// Written without spaces between words that matter: Chinese, Japanese, Korean.
    static func isCompact(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
    }

    private static let smallWords: Set<String> = [
        "the", "a", "an", "and", "with", "of", "de", "del", "la", "el", "le", "les", "con", "y", "e", "al", "alla", "di", "au", "aux", "et", "mit", "und", "com", "do", "da", "mon", "recipe",
    ]

    /// 1 for the same name, 0.8 and up when one holds the other, above 0.4 when they are
    /// close (egg fried rice for chicken fried rice), else 0.
    static func likeness(_ query: String, _ name: String) -> Double {
        let q = key(query), n = key(name)
        guard !q.isEmpty, !n.isEmpty else { return 0 }
        if q == n { return 1 }
        if isCompact(q) || isCompact(n) {
            if n.contains(q) { return 0.9 }
            if n.count >= 2, q.contains(n) { return 0.8 }
            return close(overlap(pairs(q), pairs(n)))
        }
        let qs = words(q), ns = words(n)
        let hits = qs.filter { word in ns.contains { $0 == word || (word.count >= 3 && $0.hasPrefix(word)) } }.count
        if hits == qs.count, hits > 0 { return 0.9 }
        if Set(ns).isSubset(of: qs), ns.count >= 2 { return 0.8 }
        return close(2 * Double(hits) / Double(qs.count + ns.count))
    }

    /// Whether a page titled `title` is for this dish. Stricter than `likeness`: "beef stew"
    /// is not "Chicken stew", and "胡萝卜炒肉" is not "胡萝卜炒蛋", but "紅蘿蔔炒肉絲" will do.
    static func isTitle(_ title: String, for dish: String) -> Bool {
        if isCompact(dish) {
            let wanted = commonName(key(dish)), given = commonName(key(title))
            return !wanted.isEmpty && Set(wanted).isSubset(of: given)
        }
        let stem = { (word: String) in word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word }
        let given = Set(words(key(title)).map(stem))
        return words(key(dish)).map(stem).allSatisfy { word in given.contains { $0 == word || (word.count >= 4 && $0.hasPrefix(word)) } }
    }

    /// Taiwan and the mainland call some vegetables by different names.
    private static func commonName(_ key: String) -> String {
        [("红萝卜", "胡萝卜"), ("蕃茄", "番茄"), ("西红柿", "番茄"), ("马铃薯", "土豆"), ("洋芋", "土豆"), ("鸡蛋", "蛋"), ("高丽菜", "卷心菜"), ("包菜", "卷心菜"), ("圆白菜", "卷心菜"), ("凤梨", "菠萝"), ("鲑鱼", "三文鱼")]
            .reduce(key) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// The name a Taiwanese recipe would use, in simplified characters.
    static func taiwanName(_ key: String) -> String {
        [("胡萝卜", "红萝卜"), ("西红柿", "番茄"), ("土豆", "马铃薯"), ("圆白菜", "高丽菜"), ("卷心菜", "高丽菜"), ("包菜", "高丽菜"), ("菠萝", "凤梨"), ("三文鱼", "鲑鱼")]
            .reduce(key) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    private static func close(_ share: Double) -> Double { share >= 0.5 ? share * 0.75 : 0 }

    private static func words(_ key: String) -> [String] {
        let all = key.split(separator: " ").map(String.init)
        let main = all.filter { !smallWords.contains($0) }
        return main.isEmpty ? all : main
    }

    private static func pairs(_ text: String) -> Set<String> {
        let letters = Array(text)
        guard letters.count > 1 else { return [text] }
        return Set((0..<letters.count - 1).map { String(letters[$0...($0 + 1)]) })
    }

    private static func overlap(_ a: Set<String>, _ b: Set<String>) -> Double {
        2 * Double(a.intersection(b).count) / Double(a.count + b.count)
    }

    /// The dish in a sentence: "I want to cook chicken fried rice" → "chicken fried rice",
    /// "我想做鸡肉炒饭" → "鸡肉炒饭".
    static func dish(in sentence: String) -> String {
        var text = sentence.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?。！？¿¡,，、")))
        let whole = text
        text = text.replacingOccurrences(of: "’", with: "'")
        for pattern in openers { text = text.replacing(pattern, with: "", maxReplacements: 1) }
        for pattern in closers { text = text.replacing(pattern, with: "", maxReplacements: 1) }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? whole : text
    }

    private static var openers: [Regex<Substring>] {
        [
            /^(?:(?:ok|okay|hey|um|so|today|tonight|please),?\s+)+/.ignoresCase(),
            /^(?:i(?:'d| would)? (?:want|like|feel like|love)(?: to)?|i'm going to|let's|can we|could we|how (?:do i|to))\s*(?:cook|make|have|eat|try|cooking|making)?\s+(?:some |a |an |the )?/.ignoresCase(),
            /^(?:cook|make)\s+(?:me\s+)?(?:some |a |an |the )?/.ignoresCase(),
            /^(?:我们|我們|咱们|我)?(?:今天|今晚|晚上)?(?:我)?(?:想要|想|要)(?:学做|學做|做|煮|吃|烧|燒)?(?:一个|一個|一道|个|點|点)?/,
            /^(?:今日は|今夜は)、?/,
            /^(?:오늘은?|오늘 저녁은?)\s+/,
            /^(?:hôm nay |tối nay )?(?:tôi |mình |em |chúng ta )?(?:muốn|thích)\s*(?:nấu|làm|ăn)?\s*(?:món )?/.ignoresCase(),
            /^(?:hoy |esta noche )?(?:quiero|quisiera|me gustaría|vamos a)\s+(?:cocinar|hacer|preparar|comer)\s+(?:unos |unas |una |un )?/.ignoresCase(),
            /^(?:ce soir,? )?(?:je veux|je voudrais|j'aimerais|on va)\s+(?:cuisiner|faire|préparer|manger)\s+(?:une |un |des |du |de la |de l')?/.ignoresCase(),
            /^(?:heute )?(?:ich will|ich möchte|möchte ich|wir wollen)\s+(?:heute )?(?:einen |eine |ein )?/.ignoresCase(),
            /^(?:stasera )?(?:voglio|vorrei)\s+(?:cucinare|fare|preparare|mangiare)\s+(?:una |un |gli |il |la |le |i )?/.ignoresCase(),
            /^(?:hoje )?(?:eu )?(?:quero|queria|gostaria de|vou)\s+(?:cozinhar|fazer|preparar|comer)\s+(?:uma |um )?/.ignoresCase(),
        ]
    }

    private static var closers: [Regex<Substring>] {
        [
            /\s+(?:today|tonight|for dinner|for lunch|please|recipe)$/.ignoresCase(),
            /(?:怎么做|怎麼做|的做法|吧)$/,
            /(?:を|が)?(?:作りたい|食べたい|料理したい|作って)(?:です|な|んだ)?$/,
            /の(?:作り方|レシピ)$/,
            /(?:을|를)?\s*(?:만들고|먹고|요리하고|해 먹고)\s*싶어요?$/,
            /\s+(?:kochen|machen|essen|zubereiten)$/.ignoresCase(),
        ]
    }
}
