import Accessibility
import RealityKit
import SwiftUI

/// VoiceOver in the island's space: the 3D things the player acts on say what they are and how they are
/// (`AccessibilityComponent`, words from `GameSpeech`), and VoiceOver's activate does what a tap does: a fruit on the
/// tree comes close, the fruit in front of the player opens (a banana strip at a time), a gem joins the orbit or brews
/// the elixir, the tangled dragon's knot loosens a step, the scroll opens.
@MainActor
enum VoiceOverScene {
    /// Writes every entity's words for the game's state now (`DragonImmersiveView`'s update; a component is replaced
    /// only when its words change).
    static func describe(_ roots: some Sequence<Entity>, orchard: OrchardViewModel, untangle: UntangleViewModel) {
        for entity in roots.flatMap({ [$0] + descendants(of: $0) }) {
            if let fruit = entity.components[FruitComponent.self] {
                let state = orchard.focusedFruitID == fruit.id
                    ? (orchard.orbs.indices.contains(fruit.id) && orchard.orbs[fruit.id] != .sealed
                        ? GameSpeech.fruitOpen : GameSpeech.fruitClosed)
                    : GameSpeech.onTheTree
                set(entity, label: fruit.kind.spokenName, value: state)
            } else if let orb = entity.components[OrbComponent.self], orchard.orbs.indices.contains(orb.fruitID) {
                set(entity, label: GameSpeech.gemName, value: GameSpeech.gem(orchard.orbs[orb.fruitID]))
            } else if entity.components.has(DragonBodyComponent.self) {
                set(entity, label: GameSpeech.dragonName,
                    value: GameSpeech.dragon(untangle.phase, crossings: untangle.crossingCount))
            } else if entity.components.has(ScrollHandleComponent.self) {
                set(entity, label: GameSpeech.scrollName, value: nil)
            }
        }
    }

    /// VoiceOver's activate on `entity` (or one of its parents): what a tap on it does.
    static func activate(_ entity: Entity, orchard: OrchardViewModel, untangle: UntangleViewModel,
                         scroll: StoryScroll) {
        var current: Entity? = entity
        while let found = current {
            if activateFruitOrGem(found, orchard: orchard, untangle: untangle) { return }
            if found.components.has(DragonBodyComponent.self) {
                if untangle.phase == .untangling { untangle.loosenKnot() } else { untangle.tapDragon() }
                return
            }
            if found.components.has(ScrollHandleComponent.self) {
                scroll.tap()
                return
            }
            current = found.parent
        }
    }

    /// A fruit comes close or opens a step, a gem joins the orbit or brews the elixir; false: `entity` is neither.
    private static func activateFruitOrGem(_ entity: Entity, orchard: OrchardViewModel,
                                           untangle: UntangleViewModel) -> Bool {
        if let fruit = entity.components[FruitComponent.self] {
            if orchard.focusedFruitID == fruit.id {
                orchard.openFocusedFruitStep()
            } else if untangle.phase.isOnIsland {
                orchard.focus(fruit: fruit.id)
            }
            return true
        }
        guard let orb = entity.components[OrbComponent.self], orchard.orbs.indices.contains(orb.fruitID) else {
            return false
        }
        switch orchard.orbs[orb.fruitID] {
        case .revealed: orchard.collectOrb(fruit: orb.fruitID)
        case .orbiting: orchard.brewElixir()
        case .sealed, .spent: break
        }
        return true
    }

    private static func set(_ entity: Entity, label: LocalizedStringResource, value: LocalizedStringResource?) {
        // Its words as they read now (the value's numbers filled in): written again only when they change.
        let words = label.key + "|" + (value.map { String(localized: $0) } ?? "")
        guard entity.components[SpokenWordsComponent.self]?.words != words else { return }
        entity.components.set(SpokenWordsComponent(words: words))
        var component = AccessibilityComponent()
        component.isAccessibilityElement = true
        component.label = label
        component.value = value
        component.systemActions = [.activate]
        entity.components.set(component)
    }

    private static func descendants(of entity: Entity) -> [Entity] {
        entity.children.flatMap { [$0] + descendants(of: $0) }
    }
}

/// What an entity last said to VoiceOver (`VoiceOverScene.describe`).
struct SpokenWordsComponent: Component {
    let words: String
}

extension View {
    /// Speaks the game's progress to VoiceOver as it happens (`ProgressAnnouncer`): each gem found, the elixir
    /// brewed, each change of the knot, the dragon freed. In the player's language.
    func voiceOverProgress(orchard: OrchardViewModel, untangle: UntangleViewModel, language: GameLanguage?)
        -> some View {
        modifier(VoiceOverProgress(orchard: orchard, untangle: untangle, language: language))
    }
}

private struct VoiceOverProgress: ViewModifier {
    let orchard: OrchardViewModel
    let untangle: UntangleViewModel
    let language: GameLanguage?
    @State private var announcer = ProgressAnnouncer()

    private struct Progress: Equatable {
        let gems: Int
        let brewed: Bool
        let crossings: Int?
        let free: Bool
    }

    private var progress: Progress {
        let brewed = ![.gathering, .ready, .fusing].contains(orchard.elixirState)
        return Progress(gems: orchard.orbitingCount, brewed: brewed,
                        crossings: untangle.phase == .untangling ? untangle.crossingCount : nil,
                        free: untangle.phase == .free)
    }

    func body(content: Content) -> some View {
        content.onChange(of: progress, initial: true) { _, progress in
            let said = announcer.announcements(gemsInOrbit: progress.gems, isElixirBrewed: progress.brewed,
                                               crossings: progress.crossings, isDragonFree: progress.free)
            for words in said {
                AccessibilityNotification.Announcement(language.map { $0.locale.words(words) }
                                                       ?? String(localized: words)).post()
            }
        }
    }
}
