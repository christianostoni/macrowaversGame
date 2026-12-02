import Foundation

/// The story's narration, one recording a language (`Recording`), and its subtitles: the same 15 sentences (`lines`),
/// looked up in the player's text language, each shown when the voice starts it in the recording heard.
///
/// The recordings are ElevenLabs voices made in Pika's Speech Studio (Eleven Multilingual v2, Persian Eleven v3;
/// sources in `Assets/Audio/story_narration*.mp3`, scripts in `Arte-1/docs/narration-prompts.md`). One cue a
/// sentence (the long one in two), starting when the voice does: the times are where each sentence starts after a
/// pause, found with whisper.cpp's words and the pauses (see docs/features/storytelling). A new recording needs new
/// times.
enum StoryNarration {
    struct Cue: Equatable {
        /// Seconds into the narration.
        let start: TimeInterval
        /// What the narrator says, to look up in the player's language (in English here: the string catalog's key).
        let text: LocalizedStringResource
    }

    /// One language's recording: its file, its length, and where each of the 15 sentences starts in it.
    struct Recording: Equatable, Sendable, CustomStringConvertible {
        let language: GameLanguage
        let fileName: String
        /// Length of the recording (s).
        let duration: TimeInterval
        /// Where each of `lines` starts (s).
        let starts: [TimeInterval]

        var description: String { language.rawValue }

        var cues: [Cue] { zip(starts, StoryNarration.lines).map { Cue(start: $0, text: $1) } }

        /// When the narrator says "The tree remembers you": the painting is in the window by then.
        var paintingTime: TimeInterval { starts[13] }
        /// The paper starts moving with the voice once the first sentences, at the top of the page, have been said:
        /// a little before the third (s).
        var scrollStartTime: TimeInterval { starts[2] - 1.2 }

        /// What the narrator is saying `time` s into the narration (nil before it and once it has ended).
        func subtitle(at time: TimeInterval) -> LocalizedStringResource? {
            guard time >= 0, time < duration + StoryNarration.lastCueHold else { return nil }
            return cues.last { $0.start <= time }?.text
        }

        /// How far down the page (0…1) the paper should be `time` s into the narration, for the painting to come into
        /// the window as the narrator gets to it.
        func pageProgress(at time: TimeInterval) -> Float {
            Float(min(max((time - scrollStartTime) / (paintingTime - scrollStartTime), 0), 1))
        }
    }

    /// The last subtitle stays this long after the voice ends (s).
    static let lastCueHold: TimeInterval = 1.5

    /// The story's sentences, as the narrator says them (the English is the catalog's key).
    static let lines: [LocalizedStringResource] = [
        "Once there was, once there was not.",
        "Long ago, a king planted a tree on an island floating between earth and sky.",
        "Its fruit held the light of fallen stars. And curative powers.",
        "To guard it, the king called on an old friend: a dragon of the sky.",
        "But a demon wanted that light.",
        "He could not take the fruits, so he put a curse on the dragon:",
        "“Circle the tree forever, if you leave it you will not be able to move.”",
        "He hunted the king’s family until the world forgot them.",
        "If the dragon leaves, its body knots tighter, and its heart grows angrier.",
        "Only an elixir brewed from the tree’s own fruit can soften the curse,",
        "and only patient hands can untie what it has knotted.",
        "The demon believed no hands were left to pick the fruit.",
        "But one child of the king’s line survived, and never knew it.",
        "The tree remembers you.",
        "Patience is bitter, but its fruit is sweet.",
    ]

    static let english = Recording(
        language: .english, fileName: "StoryNarration", duration: 54.70,
        starts: [0, 2.96, 8.21, 13.49, 18.30, 20.25, 23.51, 27.65, 31.09, 36.28, 40.02, 43.74, 47.30, 50.60, 52.16])
    /// Eleven v3 (Multilingual v2 has no Persian). Whisper's base model heard Persian badly (47% of the words): each
    /// start was checked against the words it did hear, all just after a pause.
    static let persian = Recording(
        language: .persian, fileName: "StoryNarration_fa", duration: 74.92,
        starts: [0, 2.52, 8.96, 15.35, 22.10, 25.18, 29.64, 36.86, 42.59, 49.25, 54.90, 58.86, 63.01, 68.22, 70.78])
    static let italian = Recording(
        language: .italian, fileName: "StoryNarration_it", duration: 57.29,
        starts: [0, 3.13, 8.21, 12.71, 16.98, 19.03, 22.65, 26.99, 31.10, 37.18, 41.39, 45.22, 48.66, 52.56, 54.22])
    static let german = Recording(
        language: .german, fileName: "StoryNarration_de", duration: 59.38,
        starts: [0, 3.06, 8.42, 13.71, 18.75, 20.93, 24.01, 29.07, 32.67, 38.35, 41.98, 45.75, 50.33, 54.83, 56.83])

    /// Every recording the game has: the narrator's voices offered in Settings.
    static let recordings = [english, persian, italian, german]

    /// The recording in `language`, or the English one should a language have none.
    static func recording(for language: GameLanguage) -> Recording {
        recordings.first { $0.language == language } ?? english
    }

    // The English recording's, as before there were others.
    static var fileName: String { english.fileName }
    static var duration: TimeInterval { english.duration }
    static var cues: [Cue] { english.cues }
    static var paintingTime: TimeInterval { english.paintingTime }
    static var scrollStartTime: TimeInterval { english.scrollStartTime }
    static func subtitle(at time: TimeInterval) -> LocalizedStringResource? { english.subtitle(at: time) }
    static func pageProgress(at time: TimeInterval) -> Float { english.pageProgress(at: time) }
}
