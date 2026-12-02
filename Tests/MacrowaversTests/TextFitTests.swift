import SwiftUI
import Testing
@testable import Macrowavers

/// Every language's words fit where the game shows them: a story page's lines on one line at full size (they would
/// shrink, then be cut), its title and hint across the card, and the subtitles in two lines. Measured by SwiftUI
/// itself (`ImageRenderer`), in the panels' own fonts and widths.
@MainActor
struct TextFitTests {
    /// The languages the game offers: a new one is checked as soon as it is in the catalog.
    private static let languages = GameLanguage.offered(from: Bundle.main.localizations)

    /// What the fruit's panel can say (`FruitPanelView`): its hints are its own, so they are listed here; a key that
    /// is no longer in the catalog fails `theFruitsHintsAreInTheCatalog`.
    private static let fruitHints = [
        "A gem for the elixir!", "You already have three gems: brew the elixir first.",
        "You already took this gem. Back to the tree it goes.", "This one goes back to the tree.",
        "The elixir is brewing.", "Snap your fingers to brew the elixir.", "Tap “Create the Elixir” to brew it.",
        "Pull to open the apple.", "Catch the worms! They are sneaky, and get fast.", "Only worms in this one.",
        "Drag the seeds around for fun.", "Pull it apart with both hands.", "Pinch a strip and peel the whole banana.",
        "Fresh orange wedges!", "Chop the pineapple with an open hand.", "Tap it to cut it open.",
        "Tap the apple to open it.", "Tap it to open it.", "Tap the banana to peel it, a strip at a time.",
    ]

    // MARK: Measuring

    /// How wide `text` is on one line, in points.
    private static func width(of text: String, in font: Font) -> CGFloat {
        let renderer = ImageRenderer(content: Text(verbatim: text).font(font).fixedSize())
        renderer.scale = 1
        return CGFloat(renderer.cgImage?.width ?? .max)
    }

    /// How tall `text` is wrapped in `width` points.
    private static func height(of text: String, in font: Font, width: CGFloat) -> CGFloat {
        let renderer = ImageRenderer(content: Text(verbatim: text).font(font)
            .frame(width: width).fixedSize(horizontal: false, vertical: true))
        renderer.scale = 1
        return CGFloat(renderer.cgImage?.height ?? .max)
    }

    private static func words(_ key: String, in language: GameLanguage) -> String {
        language.locale.words(LocalizedStringResource(String.LocalizationValue(key)))
    }

    /// Every line of every story page, the tree's hint and the fruit's hints (cut in two lines as the panel cuts
    /// them), with its language.
    private static func pageLines() -> [(language: GameLanguage, line: String)] {
        let pages = StoryStep.allCases.compactMap(\.page) + [StoryStep.rideTitle, TreeHintView.words]
        return languages.flatMap { language in
            let story = pages.flatMap(\.lines).map(language.locale.words)
            let fruit = fruitHints.flatMap { FruitPanelView.lines(of: words($0, in: language)) }
            return (story + fruit).map { (language, $0) }
        }
    }

    // MARK: The measure itself

    @Test func theMeasureTellsAShortLineFromALongOne() {
        #expect(Self.width(of: "Start", in: StoryPageCardStyle.lineFont) < StoryPageCardStyle.lineWidth)
        #expect(Self.width(of: String(repeating: "Drache ", count: 20), in: StoryPageCardStyle.lineFont)
                > StoryPageCardStyle.lineWidth)
        let font = StorySubtitleView.font
        let twoLines = Self.height(of: "A\nA", in: font, width: 600)
        #expect(Self.height(of: "A", in: font, width: 600) < twoLines)
        #expect(Self.height(of: String(repeating: "Drache ", count: 40), in: font, width: 600) > twoLines)
    }

    @Test func theFruitsHintsAreInTheCatalog() throws {
        let catalog = try TranslationTests.catalog()
        for key in Self.fruitHints {
            #expect(catalog[key] != nil, "“\(key)” is no longer in the catalog: update `fruitHints`")
        }
    }

    // MARK: The panels

    @Test func everyPageLineFitsAtFullSize() {
        for (language, line) in Self.pageLines() {
            let width = Self.width(of: line, in: StoryPageCardStyle.lineFont)
            #expect(width <= StoryPageCardStyle.lineWidth,
                    "\(language.name): “\(line)” is \(Int(width)) pt, the card has \(Int(StoryPageCardStyle.lineWidth))")
        }
    }

    @Test func everyPageTitleFitsOnOneLine() {
        let titles = StoryStep.allCases.compactMap(\.page?.title) + ["All three gems found!"]
        for language in Self.languages {
            for title in titles {
                let words = language.locale.words(title)
                let width = Self.width(of: words, in: StoryPageCardStyle.titleFont)
                #expect(width <= StoryPageCardStyle.lineWidth, "\(language.name): “\(words)” is \(Int(width)) pt")
            }
        }
    }

    @Test func everyHintUnderAPageFitsOnOneLine() {
        // The hint's icon and the space before it.
        let room = StoryPageCardStyle.lineWidth - 40
        let answers: [LocalizedStringResource] = StoryStep.allCases.compactMap {
            if case .answer(let answer) = $0.page?.advance { answer } else { nil }
        }
        for language in Self.languages {
            let hints = ["Tap to continue", "Pinch to pick a fruit",
                         "Pinch the ring of light and slide round it to turn the fruit", "Worms caught: 5/5"]
                .map { Self.words($0, in: language) } + answers.map(language.locale.words)
            for hint in hints {
                let width = Self.width(of: hint, in: StoryPageCardStyle.footerFont)
                #expect(width <= room, "\(language.name): “\(hint)” is \(Int(width)) pt, there is room for \(Int(room))")
            }
        }
    }

    @Test func everySubtitleFitsInTwoLines() {
        let font = StorySubtitleView.font
        let width = StorySubtitleView.width - 2 * StorySubtitleView.horizontalPadding
        let twoLines = Self.height(of: "A\nA", in: font, width: width)
        for language in Self.languages {
            for cue in StoryNarration.cues {
                let words = language.locale.words(cue.text)
                #expect(Self.height(of: words, in: font, width: width) <= twoLines,
                        "\(language.name): “\(words)” takes more than \(StorySubtitleView.maxLines) lines")
            }
        }
    }
}
