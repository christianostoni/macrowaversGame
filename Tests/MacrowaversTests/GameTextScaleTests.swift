import SwiftUI
import Testing
@testable import Macrowavers

/// Larger Text (`GameTextScale`): the game's panels grow with the player's text size, as a whole, up to a cap.
struct GameTextScaleTests {
    @Test func theUsualTextSizeLeavesThePanelsAsTheyAre() {
        #expect(GameTextScale(.large).panel == 1)
        #expect(GameTextScale(.large).text == 1)
    }

    @Test func largerTextMakesThePanelsLarger() {
        let sizes = DynamicTypeSize.allCases.map { GameTextScale($0).panel }
        #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(GameTextScale(.xxxLarge).panel > 1)
        #expect(GameTextScale(.xSmall).panel < 1)
    }

    @Test func thePanelsStopGrowingAtTheCap() {
        #expect(GameTextScale(.accessibility5).panel == GameTextScale.cap)
        #expect(GameTextScale(.xSmall).panel >= GameTextScale.floor)
    }

    /// The system's own controls (buttons, hints) grow with the text up to the last size within the cap.
    @Test func theSystemsTextStopsAtTheLastSizeWithinTheCap() throws {
        let largest = GameTextScale.largestSize
        #expect(GameTextScale(largest).text <= GameTextScale.cap)
        let sizes = DynamicTypeSize.allCases
        let next = try #require(sizes.firstIndex(of: largest)).advanced(by: 1)
        #expect(next == sizes.endIndex || GameTextScale(sizes[next]).text > GameTextScale.cap)
        #expect(largest > .large)
    }

    /// Past the cap the subtitles' words keep growing (on more lines): they have no frame to keep.
    @Test func pastTheCapTheSubtitlesWordsKeepGrowing() {
        let largest = GameTextScale(.accessibility5)
        #expect(largest.text > largest.panel)
        #expect(largest.isPastCap && !GameTextScale(.large).isPastCap)
    }
}
