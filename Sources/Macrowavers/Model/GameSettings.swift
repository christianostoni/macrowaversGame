import Foundation
import Observation

/// The player's settings, changed in the Settings window (`SettingsView`) and kept between launches in the app's own
/// defaults. `UserDefaults` is a "required reason" API: the app's `PrivacyInfo.xcprivacy` declares it (CA92.1, data
/// only the app itself reads).
@MainActor
@Observable
final class GameSettings {
    /// The story's music (`GameMusic`), on the island and on the ride.
    var isMusicOn: Bool {
        didSet { defaults.set(isMusicOn, forKey: Key.music) }
    }
    /// The narrator's voice reading the scroll's story (`StoryNarrator`); its subtitles show either way.
    var isNarratorVoiceOn: Bool {
        didSet { defaults.set(isNarratorVoiceOn, forKey: Key.narratorVoice) }
    }
    /// Taps instead of the gestures read from the hands: the game never asks to track them, and plays as when the
    /// player has not allowed it (a tap chops the pineapple and brews the elixir, the dragon flies itself).
    var playsWithTaps: Bool {
        didSet { defaults.set(playsWithTaps, forKey: Key.playsWithTaps) }
    }

    /// The language of the game's words (`GameLanguage`), the pages' and the subtitles': nil is the headset's own, the
    /// one visionOS picks for the app.
    var textLanguage: GameLanguage? {
        didSet { defaults.set(textLanguage?.rawValue, forKey: Key.textLanguage) }
    }

    /// The narrator's language (`StoryNarration.recordings`): nil is the text's (`voiceLanguage`).
    var narratorLanguage: GameLanguage? {
        didSet { defaults.set(narratorLanguage?.rawValue, forKey: Key.narratorLanguage) }
    }

    /// The narrator the player hears: their choice, else the text's language, else the headset's (`appLanguage`);
    /// English while that language has no recording.
    func voiceLanguage(appLanguage: GameLanguage) -> GameLanguage {
        StoryNarration.recording(for: narratorLanguage ?? textLanguage ?? appLanguage).language
    }

    /// Captions for the dragon's sounds on the island (`SoundCaptionView`): nil follows visionOS's own Closed Captions
    /// setting, true or false is the player's choice in the game.
    var soundCaptions: Bool? {
        didSet { defaults.set(soundCaptions, forKey: Key.soundCaptions) }
    }

    /// Whether the dragon's sounds are captioned, with visionOS's Closed Captions setting `systemCaptions`.
    func showsSoundCaptions(systemCaptions: Bool) -> Bool { soundCaptions ?? systemCaptions }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key {
        static let music = "isMusicOn"
        static let narratorVoice = "isNarratorVoiceOn"
        static let playsWithTaps = "playsWithTaps"
        static let textLanguage = "textLanguage"
        static let soundCaptions = "soundCaptions"
        static let narratorLanguage = "narratorLanguage"
    }

    /// `defaults`: the app's own; tests pass theirs.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Into its storage, not through `soundCaptions`: an optional is already set (to nil) here, so `@Observable`
        // would route the assignment through `didSet` and save the value just read.
        // `bool(forKey:)` once it is set: it also reads a launch argument's YES or NO.
        _soundCaptions = defaults.object(forKey: Key.soundCaptions) == nil ? nil : defaults.bool(forKey: Key.soundCaptions)
        isMusicOn = defaults.object(forKey: Key.music) as? Bool ?? true
        isNarratorVoiceOn = defaults.object(forKey: Key.narratorVoice) as? Bool ?? true
        playsWithTaps = defaults.bool(forKey: Key.playsWithTaps)
        // Into its storage, not through `textLanguage`: an optional is already set (to nil) at this point, so
        // `@Observable` routes the assignment through the full setter and `didSet` saved the value just read. A
        // value given for one launch only (a launch argument) was then kept as the player's choice.
        _textLanguage = defaults.string(forKey: Key.textLanguage).flatMap(GameLanguage.init)
        _narratorLanguage = defaults.string(forKey: Key.narratorLanguage).flatMap(GameLanguage.init)
    }
}
