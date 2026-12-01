import SwiftUI
import Testing
@testable import Macrowavers

/// Increase Contrast and Reduce Transparency (`GameContrast`): either one puts a solid backing behind the game's words.
struct GameContrastTests {
    @Test func theUsualSettingsKeepTheClearGlass() {
        #expect(!GameContrast(contrast: .standard, reducesTransparency: false).needsSolidBacking)
    }

    @Test func increaseContrastOrReduceTransparencyBacksTheWords() {
        #expect(GameContrast(contrast: .increased, reducesTransparency: false).needsSolidBacking)
        #expect(GameContrast(contrast: .standard, reducesTransparency: true).needsSolidBacking)
        #expect(GameContrast(contrast: .increased, reducesTransparency: true).needsSolidBacking)
    }

    @Test func theBackingIsDarkEnoughForWhiteWords() {
        #expect(GameContrast.backingOpacity >= 0.8)
    }
}
