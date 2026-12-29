import CookFlowCore
import Foundation

// These stand in for Foundation's versions of the same calls in the whole app, so no
// screen can forget to use the language the cook chose.

extension String {
    init(localized key: String.LocalizationValue) {
        self.init(localized: key, table: nil, bundle: AppLanguage.current.bundle, locale: AppLanguage.current.locale, comment: nil)
    }
}

extension Date {
    func formatted(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        formatted(Date.FormatStyle(date: date, time: time, locale: AppLanguage.current.locale))
    }
}
