import Foundation

/// The storytelling screens around the game, in order: the start, the story's scroll and the chapter's title
/// before the island appears, the game itself, the dragon's words once it is free, then the ride on its back: chapter
/// II, where the player feeds the dragon in the sky, the sky harder as they do well, until it is full and flies into the star
/// medallion its fruit lit up, and the story ends.
enum StoryStep: Equatable, CaseIterable {
    /// Screen 1: a lone "Start" button in the room (the launch window).
    case start
    /// Screen 2: the story's scroll (`StoryScroll`): the player opens it and reads the chapter's story in Persian,
    /// down to its painting of the tree and the dragon.
    case scroll
    /// Screen 3: the chapter's title and its proverb.
    case chapter
    /// No story text: the island, its fruit and the dragon's puzzle. Until the first ingredient is found, a hint
    /// says how to pick a fruit (`TreeHintView`).
    case adventure
    /// Screen 4: the freed dragon thanks the player.
    case gratitude
    /// Screen 5: the dragon offers to take the player to safety.
    case safety
    /// The player is ready: the room goes dark (full immersion) and they fly on the dragon's back, steering it
    /// with both hands, out of the dark into the sky.
    case ride
    /// Over the clouds: chapter II's goal (its name was tapped away before the ride began).
    case secondChapter
    /// Fruit float in the sky, harder as the player does well: they steer the dragon into the ones it likes (not the
    /// bananas, not the poisoned ones: fire burns those away) (`DragonFeast`).
    case feast
    /// A poisoned fruit shattered the medallion's last petal: the feast is lost, the player tries it again.
    case feastFailed
    /// The dragon is full: it flies on its own into the heart of the shamseh, in a rush of light.
    case finale
    /// In the light at the medallion's heart: the story's last page.
    case epilogue
    /// The player closed the story: the ride's space closes and the launch window comes back.
    case ended

    /// Where a page is shown.
    enum Anchor: Equatable {
        /// In front of the player's eyes.
        case viewer
        /// Above the dragon: it is the dragon speaking.
        case dragon
    }

    /// How the player moves on from a page.
    enum Advance: Equatable {
        /// Tapping the text goes to the next page.
        case tap
        /// An explicit answer to the page's question (its button label).
        case answer(LocalizedStringResource)
    }

    /// A page of text: a short title (some pages have none) and its lines. Words to look up in the player's language
    /// (`Locale.words`), in English here: the string catalog's keys.
    struct Page: Equatable {
        let title: LocalizedStringResource?
        let lines: [LocalizedStringResource]
        let anchor: Anchor
        let advance: Advance
    }

    /// The text of the screens shown inside the immersive space (`start` is the launch window's button).
    var page: Page? {
        switch self {
        case .start, .scroll, .adventure, .ride, .feast, .finale, .ended:
            nil
        case .chapter:
            Page(title: "Chapter I", lines: ["Patience is bitter, but its fruit is sweet."],
                 anchor: .viewer, advance: .tap)
        case .gratitude:
            Page(title: "Thank you", lines: ["You freed me from the demon's curse.", "You don't need to be afraid."],
                 anchor: .dragon, advance: .tap)
        case .safety:
            Page(title: "Thank you", lines: ["Child of the King, I will take you to safety.", "Are you ready?"],
                 anchor: .dragon, advance: .answer("I'm Ready"))
        case .secondChapter:
            // Named while the ride loaded (`rideTitle`): only its goal, without a title.
            Page(title: nil, lines: ["Feed the dragon the right plants."], anchor: .viewer, advance: .tap)
        case .feastFailed:
            Page(title: "The poison won", lines: ["The shamseh's glass is broken.", "Feed the dragon again."],
                 anchor: .viewer, advance: .answer("Try Again"))
        case .epilogue:
            Page(title: "Home at last", lines: ["The dragon is full, and the curse is gone.",
                                                "Thank you for flying with it."],
                 anchor: .viewer, advance: .answer("The End"))
        }
    }

    /// Chapter II's name, in the dark once the ride's sky is built (`DragonRideView`; a loading animation until then),
    /// as chapter I's title opens the island. No step of its own: tapping it starts the ride out of the dark.
    static let rideTitle = Page(title: "Chapter II", lines: ["Havā-tō dāram: I have your back"],
                                anchor: .viewer, advance: .tap)

    /// The room is darkened so the eyes stay on the words, the scroll's included (and on the dragon, when it speaks).
    var dimsSurroundings: Bool { page != nil || self == .scroll }

    /// The island, its fruit and the dragon are in the room (they appear after the chapter's title).
    var revealsWorld: Bool {
        switch self {
        case .start, .scroll, .chapter: false
        case .adventure, .gratitude, .safety, .ride, .secondChapter, .feast, .feastFailed, .finale, .epilogue,
             .ended:
            true
        }
    }

    /// The dragon is talking to the player: the island fades back behind it.
    var focusesOnDragon: Bool { page?.anchor == .dragon }

    /// The room is gone: the player is in the sky (full immersion), on the dragon's back.
    var isFullyImmersed: Bool {
        switch self {
        case .ride, .secondChapter, .feast, .feastFailed, .finale, .epilogue, .ended: true
        case .start, .scroll, .chapter, .adventure, .gratitude, .safety: false
        }
    }
}
