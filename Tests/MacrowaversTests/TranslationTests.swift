import Foundation
import Testing
@testable import Macrowavers

/// The game's translations: every sentence of the string catalog has its Persian, Italian and German words, with the same
/// numbers and names in them as the English one, and the hand-tracking request is asked in each language.
struct TranslationTests {
    /// The languages translated so far, besides English.
    private static let translated = ["fa", "it", "de"]

    /// The string catalog as it is in the repository (the app holds it compiled).
    static func catalog() throws -> [String: [String: Any]] {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/Macrowavers/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: [String: Any]])
    }

    /// The format specifiers of a sentence (`%lld`, `%1$lld`, `%@`), without their positions: what is filled in.
    private static func specifiers(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|ld|d|@)/).map { String($0.output.1) }.sorted()
    }

    @Test func theGameIsToldInEnglishPersianItalianAndGerman() {
        #expect(GameLanguage.offered(from: Bundle.main.localizations) == [.english, .persian, .italian, .german])
    }

    @Test(arguments: translated)
    func everySentenceHasItsTranslation(language: String) throws {
        for (key, entry) in try Self.catalog() {
            let localizations = entry["localizations"] as? [String: Any]
            let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: String]
            guard let value = unit?["value"], unit?["state"] == "translated", !value.isEmpty else {
                Issue.record("No \(language) words for “\(key)”")
                continue
            }
            #expect(Self.specifiers(value) == Self.specifiers(key), "“\(key)” in \(language): “\(value)”")
        }
    }

    @Test func theWordsAreLookedUpInTheChosenLanguage() {
        #expect(GameLanguage.italian.locale.words("Start") == "Inizia")
        #expect(GameLanguage.german.locale.words("Start") == "Starten")
        let found = 2
        #expect(GameLanguage.german.locale.words("Elixir \(found)/\(3)") == "Elixier 2/3")
        #expect(GameLanguage.italian.locale.words("Worms caught: \(found)/\(5)") == "Vermi presi: 2/5")
        // Persian writes its own digits.
        #expect(GameLanguage.persian.locale.words("Start") == "آغاز")
        #expect(GameLanguage.persian.locale.words("Elixir \(found)/\(3)") == "اکسیر ۲/۳")
    }

    @Test(arguments: translated)
    func theHandTrackingRequestIsAskedInEachLanguage(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let words = Bundle(path: path)?.localizedString(forKey: "NSHandsTrackingUsageDescription", value: nil,
                                                        table: "InfoPlist")
        let english = Bundle.main.object(forInfoDictionaryKey: "NSHandsTrackingUsageDescription") as? String
        #expect(words != nil && words != "NSHandsTrackingUsageDescription" && words != english)
    }
}
