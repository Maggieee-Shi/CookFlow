import Foundation

/// Reads the time a step states ("simmer 45 minutes", "腌30分钟") in the app's languages,
/// because the model sometimes gives a different one.
enum StepTimeReader {
    private static let hour = "hours?|hrs?|小时|小時|時間|시간|giờ|tiếng|horas?|heures?|stunden?|std|ore|ora"
    private static let minute = "minutes?|mins?|minutos?|minuten?|minuti|minuto|分钟|分鐘|分|분|phút"

    /// The longest single time stated; nil if there is none.
    static func minutes(in text: String) -> Int? {
        guard let regex = try? Regex("(\\d+)(?:\\s*(?:[-–~～]|to|bis|à|a)\\s*(\\d+))?\\s*(?:(\(hour))|(\(minute)))(?![a-z])").ignoresCase() else { return nil }
        var best: Int?
        for match in text.matches(of: regex) {
            func number(_ i: Int) -> Int? { match.output[i].substring.flatMap { Int($0) } }
            guard let low = number(1) else { continue }
            let value = max(low, number(2) ?? low) * (match.output[3].substring != nil ? 60 : 1)
            best = max(best ?? 0, value)
        }
        return best.flatMap { $0 > 0 ? min($0, 1440) : nil }
    }

    /// The model's guess, unless it can't be right: a step takes at least the time it
    /// states, and not many times more.
    static func reconcile(guess: Int, said: Int) -> Int {
        guess < said || guess > said * 3 + 10 ? said : guess
    }
}
