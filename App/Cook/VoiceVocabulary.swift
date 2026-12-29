import Foundation

/// The voice commands of one language. A sentence counts only when all of it, apart from
/// filler words, is one of these phrases.
struct VoiceVocabulary: Sendable {
    /// Chinese and Japanese don't put spaces between words; Korean uses them loosely.
    private let isSpaced: Bool
    private let fillers: [String]
    private let phrases: [String: CookingCommand]
    /// "add # minutes", with # where the number goes.
    private let addMinutes: [(before: String, after: String)]
    private let numbers: [String: Int]
    /// Hints for the speech recogniser.
    let examples: [String]

    static func of(_ language: VoiceLanguage) -> VoiceVocabulary { all[language] ?? english }

    func command(in heard: String) -> CookingCommand? {
        // Several sentences can arrive together; the last one counts.
        let sentences = heard.split(whereSeparator: { ".!?。！？\n".contains($0) })
        guard let last = sentences.last(where: { $0.contains(where: \.isLetter) }) else { return nil }
        let text = Self.normalise(String(last), isSpaced: isSpaced)
        // As heard first: "好" is a filler, but "好了" means done.
        return ([text] + withoutFillers(text)).lazy.compactMap(match).first
    }

    private func match(_ text: String) -> CookingCommand? {
        if let command = phrases[text] { return command }
        for template in addMinutes where text.count > template.before.count + template.after.count
            && text.hasPrefix(template.before) && text.hasSuffix(template.after) {
            let middle = text.dropFirst(template.before.count).dropLast(template.after.count).trimmingCharacters(in: .whitespaces)
            if let number = Int(middle) ?? numbers[middle], (1...60).contains(number) { return .addMinutes(number) }
        }
        return nil
    }

    /// The text with filler words taken away: all of them where words are spaced, and
    /// one at a time off either end where they aren't.
    private func withoutFillers(_ text: String) -> [String] {
        if isSpaced { return [text.split(separator: " ").map(String.init).filter { !fillers.contains($0) }.joined(separator: " ")] }
        var shorter: [String] = []
        var rest = text
        while let filler = fillers.first(where: { rest.count > $0.count && (rest.hasPrefix($0) || rest.hasSuffix($0)) }) {
            if rest.hasPrefix(filler) { rest.removeFirst(filler.count) } else { rest.removeLast(filler.count) }
            shorter.append(rest)
        }
        return shorter
    }

    /// `add`: "add # minutes" with # for the number; without a # it means one minute.
    private init(isSpaced: Bool = true, fillers: [String], _ groups: [(CookingCommand, [String])], add: [String], numbers: [String: Int]) {
        let clean = { (text: String) in Self.normalise(text, isSpaced: isSpaced) }
        self.isSpaced = isSpaced
        self.fillers = fillers.map(clean)
        let oneMinute = add.filter { !$0.contains("#") }
        phrases = Dictionary((groups + [(.addMinutes(1), oneMinute)]).flatMap { command, texts in texts.map { (clean($0), command) } }, uniquingKeysWith: { first, _ in first })
        addMinutes = add.filter { $0.contains("#") }.map { template in
            let parts = template.components(separatedBy: "#")
            return (clean(parts[0]), clean(parts[1]))
        }
        self.numbers = Dictionary(numbers.map { (clean($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
        examples = groups.compactMap(\.1.first) + add.prefix(1).map { $0.replacingOccurrences(of: "#", with: "5") }
    }

    /// Lower case, without punctuation, or accents where they are often left out.
    private static func normalise(_ text: String, isSpaced: Bool) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "’", with: "'").folding(options: .widthInsensitive, locale: nil)
        guard isSpaced else { return lowered.filter { $0.isLetter || $0.isNumber } }
        return lowered.folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") }).joined(separator: " ")
    }

    // MARK: Languages

    private static let all: [VoiceLanguage: VoiceVocabulary] = [
        .english: english, .chineseSimplified: chineseSimplified, .chineseTraditional: chineseTraditional, .japanese: japanese,
        .korean: korean, .vietnamese: vietnamese, .spanish: spanish, .french: french, .german: german, .italian: italian, .portuguese: portuguese,
    ]

    private static let english = VoiceVocabulary(
        fillers: ["ok", "okay", "hey", "siri", "cookflow", "please", "um", "uh", "so", "well", "now", "the", "alright"],
        [
            (.done, ["i'm done", "done", "im done", "i am done", "all done", "done with this step", "i'm done with this step", "finished", "i'm finished",
                     "i am finished", "that's done", "it's done", "go to next step", "move on"]),
            (.whatsNext, ["what's next", "next", "whats next", "what is next", "next step", "what's next step", "what is next step", "what do i do next"]),
            (.repeatStep, ["repeat that", "repeat", "repeat step", "repeat this step", "say that again", "say it again", "again", "what was that",
                           "what do i do", "current step", "read step"]),
            (.why, ["why", "why is that", "why do i do that", "why do this", "how do i know it's done", "how do i know when it's done"]),
            (.timeLeft, ["how long left", "how long", "how much time", "how much time left", "how much time is left", "how much longer", "how long is left",
                         "time left", "how many minutes left"]),
            (.pause, ["pause", "pause timer", "wait", "hold on"]),
            (.resume, ["resume", "resume timer", "continue", "keep going", "start again"]),
            (.stopListening, ["stop listening", "stop hands free", "hands free off", "turn off hands free"]),
        ],
        add: ["add # minutes", "add # minute", "add # more minutes", "add # more minute", "add another # minutes", "add another minute", "another minute", "# more minutes", "# more minute",
              "another # minutes", "give me # more minutes", "give me # more minute", "give me # minutes", "give me another # minutes",
              "add # minutes to timer", "add # minutes to this", "# minutes more", "# extra minutes"],
        numbers: ["a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
                  "fifteen": 15, "twenty": 20, "thirty": 30]
    )

    private static let chineseNumbers = ["一": 1, "二": 2, "两": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10,
                                         "十五": 15, "二十": 20, "三十": 30]

    private static let chineseSimplified = VoiceVocabulary(
        isSpaced: false, fillers: ["好的", "好", "嗯", "请", "那", "现在", "啊", "吧", "cookflow"],
        [
            (.done, ["我做好了", "做好了", "好了", "完成了", "完成", "我完成了", "做完了", "我做完了", "搞定", "搞定了", "弄好了", "我弄好了", "我好了", "这步做完了", "这一步做完了", "这一步完成了"]),
            (.whatsNext, ["下一步是什么", "下一步", "下一步做什么", "下一步干什么", "下一步干嘛", "接下来", "接下来做什么", "接下来干嘛", "接下来呢", "然后呢", "下一步呢"]),
            (.repeatStep, ["再说一遍", "重复", "重复一遍", "再说一次", "再念一遍", "你说什么", "刚才说什么", "这一步做什么", "现在做什么"]),
            (.why, ["为什么", "为什么要这样", "为什么这样做", "为什么呢", "怎么知道好了"]),
            (.timeLeft, ["还有多久", "还要多久", "还剩多久", "还剩多少时间", "还有多长时间", "还要多长时间", "还剩几分钟", "还有几分钟", "剩余时间"]),
            (.pause, ["暂停", "暂停一下", "等一下", "等等", "停一下"]),
            (.resume, ["继续", "继续计时", "接着来", "恢复"]),
            (.stopListening, ["停止聆听", "别听了", "不用听了", "关闭免提", "退出免提"]),
        ],
        add: ["加#分钟", "再加#分钟", "多加#分钟", "增加#分钟", "再来#分钟", "再给我#分钟", "多#分钟", "延长#分钟"], numbers: chineseNumbers
    )

    private static let chineseTraditional = VoiceVocabulary(
        isSpaced: false, fillers: ["好的", "好", "嗯", "請", "那", "現在", "啊", "吧", "cookflow"],
        [
            (.done, ["我做好了", "做好了", "好了", "完成了", "完成", "我完成了", "做完了", "我做完了", "搞定", "搞定了", "弄好了", "我弄好了", "我好了", "這步做完了", "這一步做完了", "這一步完成了"]),
            (.whatsNext, ["下一步是什麼", "下一步", "下一步做什麼", "下一步要做什麼", "接下來", "接下來做什麼", "接下來要做什麼", "接下來呢", "然後呢", "下一步呢"]),
            (.repeatStep, ["再說一遍", "重複", "重複一遍", "再說一次", "再唸一遍", "你說什麼", "剛才說什麼", "這一步做什麼", "現在做什麼"]),
            (.why, ["為什麼", "為什麼要這樣", "為什麼這樣做", "為什麼呢", "怎麼知道好了"]),
            (.timeLeft, ["還有多久", "還要多久", "還剩多久", "還剩多少時間", "還有多少時間", "還要多少時間", "還剩幾分鐘", "還有幾分鐘", "剩餘時間"]),
            (.pause, ["暫停", "暫停一下", "等一下", "等等", "停一下"]),
            (.resume, ["繼續", "繼續計時", "恢復"]),
            (.stopListening, ["停止聆聽", "別聽了", "不用聽了", "關閉免持", "關閉免提"]),
        ],
        add: ["加#分鐘", "再加#分鐘", "多加#分鐘", "增加#分鐘", "再來#分鐘", "再給我#分鐘", "多#分鐘", "延長#分鐘"], numbers: chineseNumbers
    )

    private static let japanese = VoiceVocabulary(
        isSpaced: false, fillers: ["ええと", "えっと", "はい", "じゃあ", "ねえ", "お願いします", "お願い", "ください", "cookflow"],
        [
            (.done, ["できました", "できた", "できたよ", "終わりました", "終わった", "終わったよ", "おわった", "おわりました", "完了", "完了しました", "済んだ", "次に進んで", "次へ進んで"]),
            (.whatsNext, ["次は何", "次は", "次", "次は何ですか", "次はなに", "次のステップ", "次のステップは", "次の手順", "次の手順は", "次は何をする", "次は何をすればいい"]),
            (.repeatStep, ["もう一度", "もう一回", "もう一度言って", "もう一回言って", "繰り返して", "なんて言った", "何て言った", "今のステップ", "今は何をする"]),
            (.why, ["なぜ", "どうして", "なんで", "なぜですか", "どうしてですか"]),
            (.timeLeft, ["あとどれくらい", "あとどのくらい", "あと何分", "あと何分ですか", "残り時間", "残り時間は", "残り何分", "あとどれぐらい"]),
            (.pause, ["一時停止", "一時停止して", "止めて", "ちょっと待って", "待って", "タイマーを止めて"]),
            (.resume, ["再開", "再開して", "続けて", "続き"]),
            (.stopListening, ["聞くのをやめて", "ハンズフリーを終了", "ハンズフリーをオフ", "ハンズフリーオフ", "ハンズフリーをやめて"]),
        ],
        add: ["あと#分追加", "#分追加", "#分追加して", "あと#分追加して", "#分足して", "あと#分足して", "#分延長", "#分延長して", "もう#分", "あと#分"],
        numbers: chineseNumbers
    )

    private static let korean = VoiceVocabulary(
        isSpaced: false, fillers: ["음", "자", "네", "저기", "이제", "cookflow", "쿡플로우"],
        [
            (.done, ["다 했어", "다 했어요", "다 됐어", "다 됐어요", "끝났어", "끝났어요", "끝", "완료", "완료했어", "완료했어요", "됐어", "됐어요", "다 했습니다"]),
            (.whatsNext, ["다음은 뭐야", "다음", "다음은", "다음 단계", "다음 단계는", "다음 단계 뭐야", "다음은 뭐예요", "다음 뭐 해", "다음에 뭐 해", "그다음은"]),
            (.repeatStep, ["다시 말해 줘", "다시 말해 주세요", "다시", "반복", "반복해 줘", "한 번 더", "한 번 더 말해 줘", "뭐라고", "뭐라고 했어", "지금 뭐 해야 해"]),
            (.why, ["왜", "왜요", "왜 그래", "왜 그렇게 해", "왜 그래야 해"]),
            (.timeLeft, ["얼마나 남았어", "얼마나 남았어요", "몇 분 남았어", "몇 분 남았어요", "남은 시간", "시간 얼마나 남았어", "얼마나 걸려"]),
            (.pause, ["일시 정지", "멈춰", "멈춰 줘", "잠깐", "잠깐만", "잠시만", "기다려", "타이머 멈춰"]),
            (.resume, ["계속", "계속해", "계속해 줘", "다시 시작", "다시 시작해", "재개"]),
            (.stopListening, ["그만 들어", "듣기 중지", "듣기 그만", "핸즈프리 꺼", "핸즈프리 꺼 줘", "핸즈프리 끄기"]),
        ],
        add: ["# 분 추가", "# 분 추가해", "# 분 추가해 줘", "# 분 더", "# 분만 더", "# 분 더 줘", "# 분 늘려 줘", "# 분 연장"],
        numbers: ["일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "칠": 7, "팔": 8, "구": 9, "십": 10, "십오": 15, "이십": 20, "삼십": 30]
    )

    private static let vietnamese = VoiceVocabulary(
        fillers: ["ok", "ừ", "ờ", "nào", "nhé", "ạ", "cookflow"],
        [
            (.done, ["xong rồi", "xong", "tôi xong rồi", "tôi làm xong rồi", "làm xong rồi", "đã xong", "tôi đã xong", "hoàn thành", "bước này xong rồi", "em xong rồi", "mình xong rồi"]),
            (.whatsNext, ["tiếp theo là gì", "tiếp theo", "bước tiếp theo", "bước tiếp theo là gì", "bước kế tiếp", "làm gì tiếp", "làm gì tiếp theo", "rồi sao nữa"]),
            (.repeatStep, ["nhắc lại", "nói lại", "nói lại đi", "nhắc lại đi", "đọc lại", "lặp lại", "nói lại lần nữa", "bước này làm gì"]),
            (.why, ["tại sao", "vì sao", "tại sao vậy", "sao lại thế", "tại sao phải làm vậy"]),
            (.timeLeft, ["còn bao lâu", "còn bao lâu nữa", "còn mấy phút", "còn mấy phút nữa", "còn bao nhiêu phút", "còn bao nhiêu thời gian", "thời gian còn lại"]),
            (.pause, ["tạm dừng", "dừng lại", "chờ chút", "chờ một chút", "đợi chút", "đợi một chút"]),
            (.resume, ["tiếp tục", "tiếp tục đi", "chạy tiếp"]),
            (.stopListening, ["ngừng nghe", "đừng nghe nữa", "tắt rảnh tay", "tắt chế độ rảnh tay"]),
        ],
        add: ["thêm # phút", "thêm # phút nữa", "cộng thêm # phút", "cho thêm # phút", "cho tôi thêm # phút", "# phút nữa"],
        numbers: ["một": 1, "hai": 2, "ba": 3, "bốn": 4, "năm": 5, "sáu": 6, "bảy": 7, "tám": 8, "chín": 9, "mười": 10, "mười lăm": 15, "hai mươi": 20, "ba mươi": 30]
    )

    private static let spanish = VoiceVocabulary(
        fillers: ["ok", "okay", "vale", "bueno", "oye", "por", "favor", "eh", "pues", "ahora", "cookflow"],
        [
            (.done, ["ya terminé", "listo", "lista", "ya", "ya está", "terminé", "he terminado", "ya he terminado", "ya acabé", "acabé", "hecho", "ya está listo", "ya está hecho", "estoy listo", "estoy lista"]),
            (.whatsNext, ["qué sigue", "siguiente", "siguiente paso", "el siguiente paso", "cuál es el siguiente paso", "qué hago después", "qué viene después", "y después", "qué viene"]),
            (.repeatStep, ["repite", "repítelo", "repite eso", "repite el paso", "otra vez", "dilo otra vez", "repetir", "qué dijiste", "qué has dicho", "qué hago"]),
            (.why, ["por qué", "por qué es eso", "por qué se hace", "y por qué", "para qué"]),
            (.timeLeft, ["cuánto falta", "cuánto queda", "cuánto tiempo queda", "cuánto tiempo falta", "cuántos minutos faltan", "cuántos minutos quedan", "tiempo restante"]),
            (.pause, ["pausa", "pausar", "espera", "un momento", "detente", "para el temporizador"]),
            (.resume, ["continúa", "continuar", "sigue", "reanudar", "reanuda", "seguir"]),
            (.stopListening, ["deja de escuchar", "no escuches más", "apaga manos libres", "desactiva manos libres"]),
        ],
        add: ["añade # minutos", "añade # minuto", "agrega # minutos", "agrega # minuto", "suma # minutos", "añade # minutos más", "agrega # minutos más", "# minutos más", "# minuto más", "dame # minutos más", "dame # minuto más", "pon # minutos más"],
        numbers: ["un": 1, "uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "quince": 15, "veinte": 20, "treinta": 30]
    )

    private static let french = VoiceVocabulary(
        fillers: ["ok", "okay", "d'accord", "alors", "euh", "maintenant", "cookflow"],
        [
            (.done, ["j'ai fini", "c'est fait", "fini", "terminé", "j'ai terminé", "c'est bon", "c'est fini", "c'est prêt", "voilà", "étape terminée"]),
            (.whatsNext, ["et après", "ensuite", "et ensuite", "la suite", "suivant", "étape suivante", "l'étape suivante", "prochaine étape", "la prochaine étape", "quelle est la prochaine étape",
                          "quelle est l'étape suivante", "qu'est-ce qu'on fait après", "qu'est-ce qui suit", "c'est quoi la suite"]),
            (.repeatStep, ["répète", "répétez", "répéter", "encore une fois", "redis-le", "tu peux répéter", "pardon", "qu'est-ce que je fais"]),
            (.why, ["pourquoi", "pourquoi ça", "et pourquoi", "pourquoi faire ça"]),
            (.timeLeft, ["combien de temps", "il reste combien de temps", "combien de temps reste-t-il", "combien de temps il reste", "encore combien de temps", "combien de minutes", "il reste combien de minutes", "temps restant"]),
            (.pause, ["pause", "mets en pause", "attends", "attendez", "un instant", "une seconde"]),
            (.resume, ["reprends", "reprendre", "continue", "continuer", "c'est reparti", "on reprend"]),
            (.stopListening, ["arrête d'écouter", "arrêtez d'écouter", "désactive les mains libres", "coupe le mains libres"]),
        ],
        add: ["ajoute # minutes", "ajoute # minute", "ajoutez # minutes", "rajoute # minutes", "rajoute # minute", "encore # minutes", "encore # minute", "# minutes de plus", "# minute de plus", "ajoute # minutes de plus"],
        numbers: ["un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "huit": 8, "neuf": 9, "dix": 10, "quinze": 15, "vingt": 20, "trente": 30]
    )

    private static let german = VoiceVocabulary(
        fillers: ["ok", "okay", "so", "bitte", "äh", "ähm", "jetzt", "gut", "also", "cookflow"],
        [
            (.done, ["ich bin fertig", "fertig", "bin fertig", "erledigt", "geschafft", "das ist fertig", "schritt fertig", "schritt erledigt", "ist erledigt"]),
            (.whatsNext, ["was kommt als nächstes", "was kommt als nächstes dran", "nächster schritt", "der nächste schritt", "was ist der nächste schritt", "was kommt danach", "was kommt dann", "und dann", "was nun", "weiter geht's mit", "als nächstes"]),
            (.repeatStep, ["wiederholen", "wiederhole das", "wiederhol das", "noch mal", "nochmal", "sag das noch mal", "sag das nochmal", "wie bitte", "was muss ich tun", "was soll ich machen"]),
            (.why, ["warum", "wieso", "warum das", "wieso das", "warum denn"]),
            (.timeLeft, ["wie lange noch", "wie viel zeit noch", "wie viel zeit ist noch übrig", "wie viele minuten noch", "wie lange dauert es noch", "wie lange dauert das noch", "restzeit"]),
            (.pause, ["pause", "pausieren", "warte", "warte mal", "moment", "moment mal", "timer anhalten"]),
            (.resume, ["weiter", "fortsetzen", "weitermachen", "mach weiter", "timer fortsetzen"]),
            (.stopListening, ["hör auf zuzuhören", "nicht mehr zuhören", "freisprechen aus", "freihändig aus", "freihändig beenden"]),
        ],
        add: ["# minuten mehr", "# minute mehr", "# minuten dazu", "füge # minuten hinzu", "füge # minute hinzu", "noch # minuten", "noch # minute", "gib mir noch # minuten", "# minuten länger", "# minuten hinzufügen", "verlängere um # minuten"],
        numbers: ["eine": 1, "ein": 1, "eins": 1, "zwei": 2, "zwo": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10, "fünfzehn": 15, "zwanzig": 20, "dreißig": 30]
    )

    private static let italian = VoiceVocabulary(
        fillers: ["ok", "okay", "va", "bene", "allora", "ehm", "adesso", "ora", "per", "favore", "cookflow"],
        [
            (.done, ["ho finito", "fatto", "finito", "ho fatto", "è fatto", "è pronto", "pronto", "terminato", "ho terminato", "passo finito"]),
            (.whatsNext, ["cosa viene dopo", "e dopo", "e poi", "prossimo", "prossimo passo", "prossimo passaggio", "il prossimo passo", "qual è il prossimo passo", "qual è il prossimo passaggio", "cosa faccio dopo", "che si fa dopo", "passo successivo"]),
            (.repeatStep, ["ripeti", "ripetilo", "ripeti il passo", "di nuovo", "ancora una volta", "puoi ripetere", "come hai detto", "cosa devo fare"]),
            (.why, ["perché", "e perché", "perché si fa", "come mai"]),
            (.timeLeft, ["quanto manca", "quanto tempo manca", "quanto tempo resta", "quanti minuti mancano", "quanto ci vuole ancora", "tempo rimasto", "tempo rimanente"]),
            (.pause, ["pausa", "metti in pausa", "aspetta", "un attimo", "un momento", "ferma il timer"]),
            (.resume, ["riprendi", "continua", "riprendere", "vai avanti", "fai ripartire il timer"]),
            (.stopListening, ["smetti di ascoltare", "non ascoltare più", "disattiva mani libere", "disattiva vivavoce", "spegni vivavoce"]),
        ],
        add: ["aggiungi # minuti", "aggiungi # minuto", "altri # minuti", "un altro minuto", "ancora # minuti", "ancora # minuto", "# minuti in più", "# minuto in più", "dammi altri # minuti", "aggiungi altri # minuti"],
        numbers: ["un": 1, "uno": 1, "due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "quindici": 15, "venti": 20, "trenta": 30]
    )

    private static let portuguese = VoiceVocabulary(
        fillers: ["ok", "okay", "tá", "bom", "então", "por", "favor", "cookflow"],
        [
            (.done, ["terminei", "pronto", "pronta", "acabei", "já terminei", "já acabei", "feito", "já está", "já tá pronto", "está pronto", "concluído", "passo concluído"]),
            (.whatsNext, ["qual é o próximo passo", "próximo", "próximo passo", "o próximo passo", "o que vem depois", "o que vem agora", "e depois", "e agora", "o que eu faço depois", "o que faço a seguir", "a seguir"]),
            (.repeatStep, ["repete", "repita", "repetir", "repete isso", "de novo", "outra vez", "fala de novo", "o que você disse", "o que eu faço"]),
            (.why, ["por quê", "por que", "por que isso", "para quê"]),
            (.timeLeft, ["quanto falta", "quanto tempo falta", "quanto tempo resta", "quantos minutos faltam", "falta quanto tempo", "falta muito", "tempo restante"]),
            (.pause, ["pausa", "pausar", "espera", "espere", "um momento", "peraí", "pausa o timer"]),
            (.resume, ["continuar", "continua", "continue", "retomar", "segue", "pode continuar"]),
            (.stopListening, ["para de ouvir", "pare de ouvir", "para de escutar", "desliga o viva-voz", "desativar mãos livres"]),
        ],
        add: ["adiciona # minutos", "adiciona # minuto", "adicione # minutos", "adicione # minuto", "mais # minutos", "mais # minuto", "acrescenta # minutos", "coloca mais # minutos", "me dá mais # minutos", "# minutos a mais", "adiciona mais # minutos"],
        numbers: ["um": 1, "dois": 2, "três": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "quinze": 15, "vinte": 20, "trinta": 30]
    )
}
