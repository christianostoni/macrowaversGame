import Foundation
import Testing
@testable import Macrowavers

/// The languages the game is told in (`GameLanguage`), and its words looked up in one of them (`Locale.words`).
struct GameLanguageTests {
    @Test func theGameOffersTheLanguagesItHasWordsFor() {
        // The app's localizations as its bundle lists them: "Base" is no language, French is not one of the game's.
        #expect(GameLanguage.offered(from: ["Base", "it", "en", "fr"]) == [.english, .italian])
        #expect(GameLanguage.offered(from: ["en"]) == [.english])
        #expect(GameLanguage.offered(from: []).isEmpty)
    }

    @Test func eachLanguageIsNamedInItsOwnWords() {
        #expect(GameLanguage.allCases.map(\.name) == ["English", "فارسی", "Italiano", "Deutsch"])
    }

    @Test func onlyPersianIsWrittenFromRightToLeft() {
        #expect(GameLanguage.allCases.filter(\.isRightToLeft) == [.persian])
    }

    @Test func wordsAreLookedUpInALocalesLanguage() {
        // English is the string catalog's own language: its words are the keys.
        let english = GameLanguage.english.locale
        #expect(english.words("Chapter I") == "Chapter I")
        let found = 2
        #expect(english.words("Elixir \(found)/\(3)") == "Elixir 2/3")
    }

    @Test func aLanguageWithoutTheWordsSaysThemInEnglish() {
        #expect(Locale(identifier: "ja").words("Chapter I") == "Chapter I")
    }

    /// The story's own text is held as words to look up, not as English: the pages, their answers, the subtitles and
    /// the icons' names.
    @Test func theStorysTextCanBeLookedUp() throws {
        let english = GameLanguage.english.locale
        let chapter = try #require(StoryStep.chapter.page)
        #expect(chapter.title.map(english.words) == "Chapter I")
        #expect(chapter.lines.map(english.words) == ["Patience is bitter, but its fruit is sweet."])
        #expect(StoryStep.secondChapter.page?.title == nil)
        guard case .answer(let answer) = try #require(StoryStep.safety.page).advance else {
            Issue.record("The dragon's question has an answer")
            return
        }
        #expect(english.words(answer) == "I'm Ready")
        #expect(StoryNarration.subtitle(at: 51).map(english.words) == "The tree remembers you.")
        #expect(english.words(AppIconChoice.redDragon.title) == "Red Dragon")
    }
}
