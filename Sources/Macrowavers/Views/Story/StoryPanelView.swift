import SwiftUI

/// The story's words inside the immersive space (a RealityView attachment): the narrator's pages in front of
/// the player, the dragon's above its body (`StoryPanelSystem` places it). The room is darkened around them
/// (`StoryStep.dimsSurroundings`, applied by the immersive view).
/// Between pages, and during the game, it is hidden in SwiftUI, never by disabling its entity (see
/// DragonImmersiveView).
struct StoryPanelView: View {
    static let attachmentID = "StoryPanel"

    @Environment(StoryViewModel.self) private var story
    /// Asked for by the ride, over its bright sky. Every page now has its own framed glass (`StoryPageView`),
    /// in the room as in the sky, so it changes nothing; it stays until `DragonRideView` stops passing it.
    var hasBackdrop = false

    var body: some View {
        ZStack {
            if let page = story.step.page {
                StoryPageView(page: page, isChapter: isNamedInGold) {
                    story.advance()
                }
                .id(story.step)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: story.step)
    }

    /// The chapters and the dragon's thanks are named in gold; the other pages' titles are plain serif.
    private var isNamedInGold: Bool {
        [.chapter, .secondChapter, .gratitude, .safety].contains(story.step)
    }
}

/// One page, tapped to go on (look at it and pinch): a question's answer is its hint, where the others say "Tap to
/// continue".
private struct StoryPageView: View {
    let page: StoryStep.Page
    let isChapter: Bool
    let advance: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: advance) {
            StoryPageCard(page: page, in: locale, isChapter: isChapter) {
                Label {
                    Text(hint)
                } icon: {
                    Image(systemName: "hand.tap")
                }
            }
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityHint("Continues the story")
    }

    /// What tapping the page does: go on, or the page's own answer to its question.
    private var hint: LocalizedStringResource {
        switch page.advance {
        case .tap: "Tap to continue"
        case .answer(let answer): answer
        }
    }
}

/// A page's look, after the design team's Lotus UI kit ("clear glass, no tint"): clear glass in their tile frame,
/// 720 × 200 pt in `ChapterPanelFrame`. A chapter's page names it in spaced gold capitals over its proverb; the
/// others have a serif title over their lines, in italic. Under the words, `footer`: the page's hint, or the ride's
/// loading animation under chapter II's name (`DragonRideView`), in the card's footer font.
/// Larger Text grows the whole card, frame and words together (`GameTextScale`): nothing inside it rewraps.
struct StoryPageCard<Footer: View>: View {
    /// Its title (some pages have none) and its lines, already in the player's language: a page of the story is
    /// looked up on the way in (`init(page:in:)`), the fruit's panel cuts its own in two first.
    let title: String?
    let lines: [String]
    let isChapter: Bool
    @ViewBuilder let footer: Footer
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.gameTextScale) private var textScale
    @Environment(\.gameContrast) private var contrast

    /// How much larger than at the usual text size.
    private var scale: CGFloat { textScale.panel }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StoryPageCardStyle.cornerRadius * scale)
        VStack(spacing: 8 * scale) {
            words
            footer
                .font(StoryPageCardStyle.footerFont(scale))
                // See-through secondary, or solid white with Increase Contrast or Reduce Transparency.
                .foregroundStyle(contrast.hintStyle)
                .padding(.top, 2 * scale)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, StoryPageCardStyle.horizontalPadding * scale)
        .frame(width: StoryPageCardStyle.size.width * scale, height: StoryPageCardStyle.size.height * scale)
        // Its words grow with the card, never on their own: the system's text size stops at the card's edge.
        .dynamicTypeSize(.large)
        .contentShape(shape)
        .contentShape(.hoverEffect, shape)
        .glassBackgroundEffect(in: shape)
        // Increase Contrast or Reduce Transparency: a dark layer behind the clear glass (`GameContrast`).
        .gameBacking(in: shape, contrast: contrast)
        .overlay {
            Image("ChapterPanelFrame")
                .resizable()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var words: some View {
        VStack(spacing: 8 * scale) {
            // A page without a title is its lines alone.
            if let title {
                if isChapter {
                    Text(title)
                        // In capitals, by the rules of the language it is in.
                        .textCase(.uppercase)
                        .font(StoryPageCardStyle.chapterFont(scale))
                        // Spaced capitals in a left-to-right language. Persian's letters are joined: spaced, they
                        // were stretched apart.
                        .tracking(layoutDirection == .rightToLeft ? 0 : 4.4 * scale)
                        .foregroundStyle(StoryPageCardStyle.gold)
                } else {
                    Text(title)
                        .font(StoryPageCardStyle.titleFont(scale))
                        .foregroundStyle(.primary)
                }
            }
            VStack(spacing: 2 * scale) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        // One size on every page and panel, one line or two.
                        .font(StoryPageCardStyle.lineFont(scale))
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
        }
        // Legible over any room, however bright.
        .shadow(color: .black.opacity(0.45), radius: 5 * scale, y: 2 * scale)
        .accessibilityElement(children: .combine)
    }
}

extension StoryPageCard {
    /// A page of the story, its words looked up in `locale`'s language (the view's own: `@Environment(\.locale)`).
    init(page: StoryStep.Page, in locale: Locale, isChapter: Bool, @ViewBuilder footer: () -> Footer) {
        self.init(title: page.title.map(locale.words), lines: page.lines.map(locale.words), isChapter: isChapter,
                  footer: footer)
    }
}

/// `StoryPageCard`'s measures and colour at the usual text size (a generic type cannot store its own); the card
/// multiplies them by its `GameTextScale`.
enum StoryPageCardStyle {
    static let size = CGSize(width: 720, height: 200)
    static let cornerRadius: CGFloat = 60
    /// The words' size (points), the same everywhere so no window reads bigger than another.
    static let lineSize: CGFloat = 26

    /// The lines' font: one line each, shrunk to 70% at most before it is cut (`TextFitTests` checks every language).
    static func lineFont(_ scale: CGFloat) -> Font {
        .system(size: lineSize * scale, weight: .medium, design: .serif).italic()
    }
    /// A page's title, when it is not a chapter's name.
    static func titleFont(_ scale: CGFloat) -> Font { .system(size: 30 * scale, weight: .bold, design: .serif) }
    /// A chapter's name, in spaced gold capitals.
    static func chapterFont(_ scale: CGFloat) -> Font { .system(size: 13 * scale, weight: .bold, design: .serif) }
    /// The hint under the words ("Tap to continue", a question's answer): the system's callout, grown with the card.
    static func footerFont(_ scale: CGFloat) -> Font {
        .system(size: GameTextScale.baseSize(of: .callout) * scale, weight: .medium)
    }

    /// At the usual text size (`TextFitTests` measures there: the card grows as a whole, so what fits there fits at
    /// every size).
    static let lineFont = lineFont(1)
    static let titleFont = titleFont(1)
    static let footerFont = footerFont(1)
    /// Room on either side of the words.
    static let horizontalPadding: CGFloat = 48
    /// How wide a line can be.
    static var lineWidth: CGFloat { size.width - 2 * horizontalPadding }
    /// The kit's gold for the chapter's name over clear glass (#f2cf86).
    static let gold = Color(red: 0.95, green: 0.81, blue: 0.53)
}

#Preview {
    StoryPanelView()
        .environment(StoryViewModel())
}
