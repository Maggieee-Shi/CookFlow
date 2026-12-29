import Foundation

/// Times a Chinese step from its own words: "腌约10分钟" is ten minutes with little to do,
/// "加入葱段拌炒" two or three at the wok.
enum ChineseStep {
    static func read(_ text: String) -> (minutes: Int, hands: Int, equipment: EquipmentKind?)? {
        guard text.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }),
              !text.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) else { return nil }
        // Every time that is mentioned counts: "先煮10分钟，再焖5分钟".
        var said = 0
        for match in text.matches(of: /([0-9]+)(?:\s*[-~～–至到]\s*([0-9]+))?\s*(分钟|分鐘|小时|小時|个小时|個小時)/) {
            let value = Int(match.2 ?? match.1) ?? 0
            said += match.3.contains("时") || match.3.contains("時") ? value * 60 : value
        }
        if text.contains(/半(?:个|個)?(?:小时|小時)/) { said += 30 }
        if said == 0, text.contains(/隔夜|过夜|過夜/) { said = 480 }

        let waits = text.contains(/腌|醃|焖|燜|炖|燉|煮|蒸|烤|浸泡|泡发|泡發|静置|靜置|冷藏|冰箱|隔夜|过夜|過夜|醒面|醒麵|发酵|發酵/)
        let cooks = text.contains(/炒|爆香|煎|炸|下锅|下鍋|热锅|熱鍋|油锅|油鍋|锅|鍋/)
        let simmers = text.contains(/焖|燜|炖|燉|煮|蒸/)
        let guess = simmers ? 10 : waits ? 10 : cooks ? 3 : text.contains(/切|洗|剁|去皮|备料|備料/) ? 5 : 2
        let minutes = min(max(said > 0 ? said : guess, 1), 1440)
        // Seconds and minutes of stir-frying are busy; longer cooking mostly isn't.
        let hands = waits && !(cooks && !simmers) ? min(2, minutes) : minutes
        let equipment: EquipmentKind? = text.contains(/烤箱/) ? .oven : text.contains(/炒|爆香|煎|炸|热锅|熱鍋/) ? .wok : cooks || simmers ? .burner : nil
        return (minutes, hands, equipment)
    }
}
