import SwiftUI

/// Increase Contrast and Reduce Transparency, the player's accessibility settings: with either one on, the game's
/// words get a solid dark backing (the story's cards behind their glass, the feast's words, the scroll's hints) and
/// the hints under the cards are solid white, not the see-through secondary style. With both off the cards keep the
/// design team's clear glass. The subtitles and sound captions always have their backing.
struct GameContrast: Equatable {
    /// The backing's darkness, as the subtitles'.
    static let backingOpacity: Double = 0.85

    let needsSolidBacking: Bool

    init(contrast: ColorSchemeContrast, reducesTransparency: Bool) {
        needsSolidBacking = contrast == .increased || reducesTransparency
    }

    /// The hints' style under a card: see-through secondary, or solid white.
    var hintStyle: AnyShapeStyle {
        needsSolidBacking ? AnyShapeStyle(Color.white) : AnyShapeStyle(.secondary)
    }
}

extension EnvironmentValues {
    /// The game's contrast for the player's settings (`GameContrast`).
    var gameContrast: GameContrast {
        GameContrast(contrast: colorSchemeContrast, reducesTransparency: accessibilityReduceTransparency)
    }
}

extension View {
    /// A dark backing behind this view in `shape` when the player's settings ask for one (`GameContrast`).
    func gameBacking(in shape: some InsettableShape, contrast: GameContrast) -> some View {
        background {
            if contrast.needsSolidBacking {
                shape.fill(.black.opacity(GameContrast.backingOpacity))
            }
        }
    }
}
