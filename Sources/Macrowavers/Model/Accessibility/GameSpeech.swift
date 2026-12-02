import Foundation

/// What VoiceOver says about the 3D things the player acts on (`AccessibilityComponent` values, `VoiceOverScene`):
/// their names and their state, in the player's language.
enum GameSpeech {
    static let gemName: LocalizedStringResource = "Gem"
    static let dragonName: LocalizedStringResource = "Dragon"
    static let scrollName: LocalizedStringResource = "Scroll"
    static let onTheTree: LocalizedStringResource = "On the tree"
    static let fruitClosed: LocalizedStringResource = "Closed"
    static let fruitOpen: LocalizedStringResource = "Open"

    /// Where a gem is.
    static func gem(_ state: OrbState) -> LocalizedStringResource {
        switch state {
        case .sealed: "Inside its fruit"
        case .revealed: "Found"
        case .orbiting: "In orbit"
        case .spent: "In the elixir"
        }
    }

    /// What the dragon is doing (`crossings`: its knot's, in the puzzle).
    static func dragon(_ phase: DragonPhase, crossings: Int) -> LocalizedStringResource {
        switch phase {
        case .captive, .alerted: "Circling the tree"
        case .receivingElixir: "Waiting for the elixir"
        case .approaching, .landing: "Flying to you"
        case .untangling: crossings == 1 ? "Tangled: 1 crossing" : "Tangled: \(crossings) crossings"
        case .free: "Free"
        }
    }
}

extension FruitKind {
    /// The fruit's name, for VoiceOver.
    var spokenName: LocalizedStringResource {
        switch self {
        case .apple: "Apple"
        case .pomegranate: "Pomegranate"
        case .banana: "Banana"
        case .orange: "Orange"
        case .pineapple: "Pineapple"
        }
    }
}

/// The progress VoiceOver speaks as it happens: each gem found, the elixir brewed, each change of the knot, the
/// dragon freed. It compares each look at the game with the last; the first look says nothing.
struct ProgressAnnouncer {
    private struct Look {
        let gems: Int
        let brewed: Bool
        let crossings: Int?
        let free: Bool
    }

    private var last: Look?

    mutating func announcements(gemsInOrbit gems: Int, isElixirBrewed brewed: Bool, crossings: Int?,
                                isDragonFree free: Bool) -> [LocalizedStringResource] {
        defer { last = Look(gems: gems, brewed: brewed, crossings: crossings, free: free) }
        guard let last else { return [] }
        var said: [LocalizedStringResource] = []
        if gems > last.gems { said.append("Gem \(gems) of \(Elixir.ingredientCount)") }
        if brewed && !last.brewed { said.append("The elixir is ready") }
        if let crossings, let before = last.crossings, crossings != before, crossings > 0 {
            said.append(crossings == 1 ? "1 crossing left" : "\(crossings) crossings left")
        }
        if free && !last.free { said.append("The dragon is free") }
        return said
    }
}
