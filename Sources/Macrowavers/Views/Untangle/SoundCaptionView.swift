import SwiftUI
import UIKit

/// Captions for the island dragon's sounds (a RealityView attachment), for players who cannot hear them: "[the dragon
/// growls]" when it is about to lose its temper, its roar, its thrashing and its swoop. Placed like the subtitles, a
/// little below the gaze (`StorySubtitleComponent`), for `duration` s; with an arrow towards the dragon when it was
/// out of view, as spatial sound tells a hearing player where to look.
/// Shown when visionOS's Closed Captions setting is on, unless the player chose otherwise in Settings
/// (`GameSettings.soundCaptions`). Hidden in SwiftUI, never by disabling its entity (see DragonImmersiveView).
struct SoundCaptionView: View {
    static let attachmentID = "SoundCaption"
    /// How long a caption stays (s).
    static let duration: Duration = .seconds(2.5)

    @Environment(UntangleViewModel.self) private var viewModel
    @Environment(GameSettings.self) private var settings
    @Environment(\.gameTextScale) private var textScale
    @State private var systemCaptions = UIAccessibility.isClosedCaptioningEnabled

    private var caption: SoundCaption? {
        settings.showsSoundCaptions(systemCaptions: systemCaptions) ? viewModel.soundCaption : nil
    }

    var body: some View {
        let scale = textScale.panel
        ZStack {
            if let caption {
                HStack(spacing: 10 * scale) {
                    if caption.direction == .left { arrow("arrow.left") }
                    if caption.direction == .behind { arrow("arrow.uturn.down") }
                    Text(caption.sound.caption)
                        .font(StorySubtitleView.font(scale).italic())
                        // The arrows point where the dragon is, whatever way the language reads.
                        .environment(\.layoutDirection, .leftToRight)
                    if caption.direction == .right { arrow("arrow.right") }
                }
                .environment(\.layoutDirection, .leftToRight)
                .foregroundStyle(.white)
                .padding(.horizontal, 22 * scale)
                .padding(.vertical, 10 * scale)
                .background(.black.opacity(0.85), in: .capsule)
                .id(caption.id)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .task(id: caption.id) {
                    try? await Task.sleep(for: Self.duration)
                    guard !Task.isCancelled else { return }
                    viewModel.clearSoundCaption(caption)
                }
            }
        }
        .dynamicTypeSize(.large)
        .animation(.easeInOut(duration: 0.3), value: caption)
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.closedCaptioningStatusDidChangeNotification)) { _ in
            systemCaptions = UIAccessibility.isClosedCaptioningEnabled
        }
    }

    private func arrow(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(StorySubtitleView.font(textScale.panel).weight(.bold))
            .accessibilityHidden(true)
    }
}
