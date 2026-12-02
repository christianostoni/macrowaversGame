import AVFoundation
import Foundation
import Testing
@testable import Macrowavers

/// The narrator in several languages (`StoryNarration.Recording`): each recording's own cue times for the same 15
/// sentences, the voice the player hears (`GameSettings.voiceLanguage`), and the scroll following that voice.
struct NarrationRecordingTests {
    @Test func theGameHasItsNarratorInEveryLanguage() {
        #expect(StoryNarration.recordings.map(\.language) == [.english, .persian, .italian, .german])
    }

    @Test(arguments: StoryNarration.recordings)
    func eachRecordingTimesTheSameSentences(recording: StoryNarration.Recording) throws {
        #expect(recording.starts.count == StoryNarration.lines.count)
        #expect(recording.starts.first == 0)
        #expect(zip(recording.starts, recording.starts.dropFirst()).allSatisfy { $0 < $1 })
        #expect(try #require(recording.starts.last) < recording.duration)
        // The painting is in the window as the narrator says "The tree remembers you".
        #expect(recording.paintingTime == recording.starts[13])
        #expect(recording.scrollStartTime > 0 && recording.scrollStartTime < recording.paintingTime)
        #expect(recording.subtitle(at: recording.starts[13] + 0.1)?.key == "The tree remembers you.")
    }

    @Test(arguments: StoryNarration.recordings)
    func eachRecordingIsInTheAppAsLongAsItsTimesSay(recording: StoryNarration.Recording) throws {
        let url = try #require(Bundle.main.url(forResource: recording.fileName, withExtension: "m4a"))
        let file = try AVAudioFile(forReading: url)
        let seconds = Double(file.length) / file.processingFormat.sampleRate
        #expect(abs(seconds - recording.duration) < 0.15, "\(recording.fileName): \(seconds) s")
    }

    @Test func eachLanguageHearsItsOwnNarrator() {
        for language in GameLanguage.allCases {
            #expect(StoryNarration.recording(for: language).language == language)
        }
    }
}

@MainActor
struct NarratorVoiceSettingTests {
    private let suiteName = "NarratorVoiceSettingTests-\(UUID().uuidString)"

    private func settings() -> (GameSettings, UserDefaults) {
        let defaults = UserDefaults(suiteName: suiteName)!
        return (GameSettings(defaults: defaults), defaults)
    }

    @Test func theVoiceFollowsTheTextUntilThePlayerChoosesIt() {
        let (settings, defaults) = settings()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(settings.narratorLanguage == nil)
        #expect(settings.voiceLanguage(appLanguage: .german) == .german)
        settings.textLanguage = .italian
        #expect(settings.voiceLanguage(appLanguage: .german) == .italian)
        settings.textLanguage = .persian
        #expect(settings.voiceLanguage(appLanguage: .german) == .persian)
        // Persian words with the German voice.
        settings.narratorLanguage = .german
        #expect(settings.voiceLanguage(appLanguage: .english) == .german)
        #expect(GameSettings(defaults: defaults).narratorLanguage == .german)
    }
}
