import SwiftUI
import UIKit

/// How much larger the game's panels are drawn for the player's text size (Larger Text in the headset's settings):
/// the story's cards, the subtitles, the scroll's hint, the orbit's label and the launch window grow as a whole,
/// frame and words together, so nothing rewraps or distorts and every line fits as it does at the usual size
/// (`TextFitTests`). The factor is the body text's own growth, held between `floor` and `cap`: past the cap a card
/// would cover too much of the view.
struct GameTextScale: Equatable {
    /// The panels grow at most this much (a story card: 720 pt wide at the usual size, ~1150 pt at the cap).
    static let cap: CGFloat = 1.6
    /// And shrink at most this much, for the smallest text sizes.
    static let floor: CGFloat = 0.8

    /// How much the body text grows at this size (1 at the usual size), uncapped.
    let text: CGFloat

    /// How much the panels grow: the text's growth, between `floor` and `cap`.
    var panel: CGFloat { min(max(text, Self.floor), Self.cap) }

    /// The player's text is larger than the panels go: the subtitles keep growing on more lines.
    var isPastCap: Bool { text > Self.cap }

    init(_ size: DynamicTypeSize) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        text = UIFontMetrics(forTextStyle: .body).scaledValue(for: 1000, compatibleWith: traits) / 1000
    }

    /// The largest text size within the cap: the system's own controls (buttons, hint labels) grow with the text up
    /// to it (`.dynamicTypeSize(...largestSize)`), as far as the panels around them do.
    static let largestSize = DynamicTypeSize.allCases.last { GameTextScale($0).text <= cap } ?? .large

    /// A text style's size at the usual text size (points), to grow by `panel` instead of by the system.
    static func baseSize(of style: UIFont.TextStyle) -> CGFloat {
        UIFont.preferredFont(forTextStyle: style,
                             compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
    }
}

extension View {
    /// The system's text in this view grows no further than the game's panels (`GameTextScale.largestSize`).
    func gameTextSizeLimit() -> some View {
        dynamicTypeSize(...GameTextScale.largestSize)
    }
}

extension EnvironmentValues {
    /// The game's scale for the player's text size (`GameTextScale`).
    var gameTextScale: GameTextScale { GameTextScale(dynamicTypeSize) }
}
