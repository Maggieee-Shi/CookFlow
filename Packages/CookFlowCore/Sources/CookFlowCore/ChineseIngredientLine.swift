import Foundation

/// Reads a Chinese ingredient line, where the amount usually comes last:
/// "牛肉 300克", "番茄醬：2大匙", "[腌料]米酒 1大匙", "盐 适量", but also "300克牛肉".
enum ChineseIngredientLine {
    static func parse(_ line: String) -> IngredientDraft? {
        guard line.unicodeScalars.contains(where: { (0x3400...0x9FFF).contains($0.value) }) else { return nil }
        let isOptional = line.contains(/可选|可選|可省略|可不加/)
        // The part of the dish it is for, and notes in brackets, aren't its name.
        var text = line.replacing(/^\s*[\[【][^\]】]*[\]】]\s*/, with: "").replacing(/[（(][^）)]*[）)]/, with: "")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "•·-*:：,，。;；")))
        guard !text.isEmpty else { return nil }

        if let match = text.wholeMatch(of: /(.+?)\s*[:：]?\s*(?:适量|適量|少许|少許|酌量|随意|隨意|若干)/) {
            return draft(String(match.1), 0, nil, isOptional)
        }
        if let match = text.wholeMatch(of: /(.*?[^0-9.\/\s:：约約])\s*[:：]?\s*(?:约|約)?\s*([0-9.\/¼½¾⅓⅔⅛]+)(?:\s*[-~～–至到]\s*([0-9.\/¼½¾⅓⅔⅛]+))?\s*(\p{L}{0,4})/) {
            return draft(String(match.1), max(number(match.2), match.3.map(number) ?? 0), String(match.4), isOptional)
        }
        if let match = text.wholeMatch(of: /(.+?)\s*[:：]?\s*([一二两兩三四五六七八九十半])(大勺|小勺|大匙|小匙|汤匙|湯匙|茶匙|勺|匙|个|個|根|支|瓣|片|块|塊|颗|顆|只|隻|条|條|把|碗|杯|斤|小撮|撮|包|盒|棵|朵|段)/) {
            return draft(String(match.1), count(match.2), String(match.3), isOptional)
        }
        if let match = text.wholeMatch(of: /([0-9.\/¼½¾⅓⅔⅛]+)\s*(公克|克|公斤|千克|毫升|大勺|小勺|大匙|小匙|汤匙|湯匙|茶匙|勺|匙|个|個|根|支|瓣|片|块|塊|颗|顆|只|隻|条|條|把|碗|杯|斤|撮|包|盒|棵|朵|段|kg|g|ml)\s*(?:的)?(.+)/) {
            return draft(String(match.3), number(match.1), String(match.2), isOptional)
        }
        return nil
    }

    private static func draft(_ name: String, _ quantity: Double, _ unit: String?, _ isOptional: Bool) -> IngredientDraft? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ":：,，")))
        guard !name.isEmpty else { return nil }
        // Grams and millilitres are written "g" and "ml" everywhere; spoons stay Chinese.
        let known = unit.flatMap(UnitNormalizer.knownUnit)
        let shown = known.flatMap { UnitNormalizer.metricUnits.contains($0) ? $0 : nil } ?? unit
        // "鸡蛋 2个" is two eggs, shown as "2".
        let plain = shown.map { ["", "个", "個", "颗", "顆", "只", "隻"].contains($0) } ?? true
        return IngredientDraft(name: name, quantity: quantity, unit: plain || quantity == 0 ? nil : shown, isOptional: isOptional)
    }

    private static func number(_ text: Substring) -> Double { AmountParser.parse(String(text)).quantity }

    private static func count(_ text: Substring) -> Double {
        if text == "半" { return 0.5 }
        if text == "两" || text == "兩" { return 2 }
        return Double((Array("一二三四五六七八九十").firstIndex { String($0) == text } ?? 0) + 1)
    }
}
