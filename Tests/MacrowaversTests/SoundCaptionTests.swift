import Foundation
import Testing
@testable import Macrowavers

/// The island dragon's sounds and their captions: which sound a change of the dragon makes (`DragonSoundCue`, shared
/// by the speaker and the captions), where the dragon is when it is out of view (`CaptionDirection`), the caption on
/// screen (`UntangleViewModel.soundCaption`) and when captions show (`GameSettings.soundCaptions`).
struct DragonSoundCueTests {
    @Test func aCalmDragonMakesNoSound() {
        var cue = DragonSoundCue()
        #expect(cue.sounds(mood: .calm, action: nil, maneuver: nil).isEmpty)
        #expect(cue.sounds(mood: .calm, action: nil, maneuver: .orbit).isEmpty)
    }

    @Test func itGrowlsOnceWhenItIsAboutToLoseItsTemper() {
        var cue = DragonSoundCue()
        _ = cue.sounds(mood: .calm, action: nil, maneuver: nil)
        #expect(cue.sounds(mood: .restless, action: nil, maneuver: nil) == [.growl])
        #expect(cue.sounds(mood: .restless, action: nil, maneuver: nil).isEmpty)
    }

    @Test func eachMoveOfItsFitHasItsSound() {
        var cue = DragonSoundCue()
        #expect(cue.sounds(mood: .wriggling, action: .rearUp, maneuver: nil) == [.roar])
        #expect(cue.sounds(mood: .wriggling, action: .turn(angle: 1), maneuver: nil) == [.rumble])
        #expect(cue.sounds(mood: .wriggling, action: .tailLash, maneuver: nil) == [.whoosh])
        #expect(cue.sounds(mood: .wriggling, action: .coil, maneuver: nil) == [.whoosh])
        #expect(cue.sounds(mood: .wriggling, action: .coil, maneuver: nil).isEmpty)
    }

    @Test func itSwoopsWhenItFliesToThePlayer() {
        var cue = DragonSoundCue()
        _ = cue.sounds(mood: .calm, action: nil, maneuver: .orbit)
        #expect(cue.sounds(mood: .calm, action: nil, maneuver: .approach) == [.whoosh])
    }

    @Test func everySoundHasItsCaption() {
        #expect(Set(DragonSound.allCases.map(\.caption.key)).count == DragonSound.allCases.count)
        #expect(DragonSound.growl.caption.key == "[the dragon growls]")
    }
}

struct CaptionDirectionTests {
    private let eyes = SIMD3<Float>(0, 1.5, 0)
    private let forward = SIMD3<Float>(0, 0, -1)

    private func direction(toward point: SIMD3<Float>) -> CaptionDirection? {
        CaptionDirection.of(source: eyes + point, eyes: eyes, forward: forward)
    }

    @Test func aDragonInViewNeedsNoArrow() {
        #expect(direction(toward: SIMD3(0, 0, -2)) == nil)
        #expect(direction(toward: SIMD3(0.8, 0, -2)) == nil)
        // Above or below the gaze, but ahead: in view.
        #expect(direction(toward: SIMD3(0, 1.5, -2)) == nil)
    }

    @Test func aDragonOutOfViewIsPointedAt() {
        #expect(direction(toward: SIMD3(-2, 0, -0.5)) == .left)
        #expect(direction(toward: SIMD3(2, 0, -0.5)) == .right)
        #expect(direction(toward: SIMD3(0.3, 0, 2)) == .behind)
    }
}

@MainActor
struct SoundCaptionStateTests {
    @Test func aSoundShowsItsCaption() {
        let viewModel = UntangleViewModel()
        #expect(viewModel.soundCaption == nil)
        viewModel.heard(.roar, from: .left)
        #expect(viewModel.soundCaption?.sound == .roar && viewModel.soundCaption?.direction == .left)
    }

    @Test func anOldCaptionGoingAwayLeavesTheNewOne() throws {
        let viewModel = UntangleViewModel()
        viewModel.heard(.growl, from: nil)
        let first = try #require(viewModel.soundCaption)
        viewModel.heard(.roar, from: nil)
        viewModel.clearSoundCaption(first)
        #expect(viewModel.soundCaption?.sound == .roar)
        viewModel.clearSoundCaption(try #require(viewModel.soundCaption))
        #expect(viewModel.soundCaption == nil)
    }
}

@MainActor
struct SoundCaptionSettingTests {
    private let suiteName = "SoundCaptionSettingTests-\(UUID().uuidString)"

    @Test func captionsFollowVisionOSUntilThePlayerChooses() {
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = GameSettings(defaults: defaults)
        #expect(settings.soundCaptions == nil)
        #expect(settings.showsSoundCaptions(systemCaptions: true))
        #expect(!settings.showsSoundCaptions(systemCaptions: false))

        settings.soundCaptions = true
        #expect(settings.showsSoundCaptions(systemCaptions: false))
        #expect(GameSettings(defaults: defaults).soundCaptions == true)
        settings.soundCaptions = false
        #expect(!GameSettings(defaults: defaults).showsSoundCaptions(systemCaptions: true))
    }

    /// A launch argument (`-soundCaptions YES`, while testing) arrives as text.
    @Test func aYesOrNoFromTheLaunchLineIsRead() {
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("YES", forKey: "soundCaptions")
        #expect(GameSettings(defaults: defaults).soundCaptions == true)
        defaults.set("NO", forKey: "soundCaptions")
        #expect(GameSettings(defaults: defaults).soundCaptions == false)
    }
}
