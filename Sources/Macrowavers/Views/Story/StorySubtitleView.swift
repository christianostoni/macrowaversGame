import RealityKit
import SwiftUI

/// The narrator's subtitles (a RealityView attachment): a little below the player's gaze, following it lazily
/// (`GazeFollow`, placed by `StorySubtitleSystem`), facing them. Hidden in SwiftUI when the narrator is silent, never
/// by disabling its entity (see DragonImmersiveView).
struct StorySubtitleView: View {
    static let attachmentID = "StorySubtitle"
    /// The words' font, and the most lines they take (`TextFitTests` checks every language).
    static let font = Font.title3.weight(.medium)
    static let maxLines = 2
    static let width: CGFloat = 720
    static let horizontalPadding: CGFloat = 22

    let scroll: StoryScroll

    var body: some View {
        ZStack {
            if let subtitle = scroll.subtitle {
                Text(subtitle)
                    .font(Self.font)
                    // Solid white, not `.secondary`: that style is see-through, made for glass, and the scroll's
                    // paper showed through the words while the player read along on it.
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(Self.maxLines)
                    // Its full height: wrapped on two lines, the background covers both.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Self.horizontalPadding)
                    .padding(.vertical, 10)
                    // Dark enough to read over the scroll's light paper and its painting.
                    .background(.black.opacity(0.85), in: .rect(cornerRadius: 18))
                    .id(subtitle.key)
                    .transition(.opacity)
                    .accessibilityLabel(Text("Narrator: \(Text(subtitle))"))
            }
        }
        .frame(width: Self.width)
        .animation(.easeInOut(duration: 0.3), value: scroll.subtitle)
    }
}

/// The subtitles' place, the tree's hint's (`TreeHintView`) and every window that glides after the gaze (the
/// dragon's words, the ride's): `GazeFollow` from the tracked eyes, `distance` away, raised by `lift` (m) so windows
/// that glide together keep their own heights.
struct StorySubtitleComponent: Component {
    let viewer: ViewerTracker
    var distance = GazeFollow.distance
    var lift: Float = 0
    var follow = GazeFollow()
}

struct StorySubtitleSystem: System {
    static let query = EntityQuery(where: .has(StorySubtitleComponent.self))

    init(scene: RealityKit.Scene) {}

    @MainActor
    static func registerAll() {
        StorySubtitleComponent.registerComponent()
        registerSystem()
    }

    func update(context: SceneUpdateContext) {
        let deltaTime = Float(context.deltaTime)
        for entity in context.entities(matching: Self.query, updatingSystemWhen: .rendering) {
            guard var state = entity.components[StorySubtitleComponent.self] else { continue }
            let eyes = state.viewer.viewerPose()
            let direction = state.follow.update(forward: eyes.forward, deltaTime: deltaTime)
            entity.setPosition(eyes.position + direction * state.distance + SIMD3(0, state.lift, 0), relativeTo: nil)
            entity.components.set(state)
        }
    }
}
