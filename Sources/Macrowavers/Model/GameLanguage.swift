import Foundation

/// The languages the game is told in. The player's choice is kept in `GameSettings`; the words themselves are in the
/// string catalog (`Localizable.xcstrings`), whose own language is English: the English words are its keys.
enum GameLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case persian = "fa"
    case italian = "it"
    case german = "de"

    var id: Self { self }

    var locale: Locale { Locale(identifier: rawValue) }

    /// Its name in its own words, the same whatever language the game is in: a player looking for their language
    /// reads it there.
    var name: String {
        switch self {
        case .english: "English"
        case .persian: "فارسی"
        case .italian: "Italiano"
        case .german: "Deutsch"
        }
    }

    /// Written from right to left: the game's panels are laid out that way round too.
    var isRightToLeft: Bool { locale.language.characterDirection == .rightToLeft }

    /// The language visionOS picked for the app from the player's own list (English when none of the game's).
    static var app: GameLanguage {
        Bundle.main.preferredLocalizations.lazy.compactMap { GameLanguage(rawValue: $0) }.first ?? .english
    }

    /// The languages the game has words for, among an app's localizations (`Bundle.localizations`: "en", "Base"…).
    static func offered(from localizations: [String]) -> [GameLanguage] {
        allCases.filter { localizations.contains($0.rawValue) }
    }
}

extension Locale {
    /// `words` in this locale's language, its numbers written its way; in English where the string catalog has no
    /// words for it. For the text SwiftUI cannot look up by itself (`Text("…")` reads the catalog in its
    /// environment's locale): text held by the model, or text a view measures or cuts before showing it.
    /// Not `String(localized:locale:)`: that locale only writes the numbers, the words stay in the app's language.
    func words(_ words: LocalizedStringResource) -> String {
        var words = words
        words.locale = self
        return String(localized: words)
    }
}
