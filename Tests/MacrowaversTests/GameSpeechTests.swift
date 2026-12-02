import Foundation
import Testing
@testable import Macrowavers

/// VoiceOver: what the 3D things say (`GameSpeech`) and the progress spoken as it happens (`ProgressAnnouncer`).
struct GameSpeechTests {
    @Test func everyFruitHasItsName() {
        let names = FruitKind.allCases.map(\.spokenName.key)
        #expect(Set(names).count == FruitKind.allCases.count)
        #expect(FruitKind.pomegranate.spokenName.key == "Pomegranate")
    }

    @Test func aGemSaysWhereItIs() {
        #expect(GameSpeech.gem(.revealed).key == "Found")
        #expect(GameSpeech.gem(.orbiting(slot: 1)).key == "In orbit")
        #expect(GameSpeech.gem(.spent).key == "In the elixir")
    }

    @Test func theDragonSaysWhatItIsDoing() {
        #expect(GameSpeech.dragon(.captive, crossings: 0).key == "Circling the tree")
        #expect(GameSpeech.dragon(.untangling, crossings: 1).key == "Tangled: 1 crossing")
        #expect(GameSpeech.dragon(.untangling, crossings: 3).key == "Tangled: %lld crossings")
        #expect(GameSpeech.dragon(.free, crossings: 0).key == "Free")
    }
}

struct ProgressAnnouncerTests {
    private struct State {
        var gems = 0
        var brewed = false
        var crossings: Int?
        var free = false
    }

    private func say(_ announcer: inout ProgressAnnouncer, _ state: State) -> [String] {
        announcer.announcements(gemsInOrbit: state.gems, isElixirBrewed: state.brewed, crossings: state.crossings,
                                isDragonFree: state.free).map(\.key)
    }

    @Test func theFirstLookSaysNothing() {
        var announcer = ProgressAnnouncer()
        #expect(say(&announcer, State(gems: 2, brewed: false, crossings: 3)).isEmpty)
    }

    @Test func eachGemFoundIsCounted() {
        var announcer = ProgressAnnouncer()
        _ = say(&announcer, State())
        #expect(say(&announcer, State(gems: 1)) == ["Gem %lld of %lld"])
        #expect(say(&announcer, State(gems: 1)).isEmpty)
    }

    @Test func theElixirAndTheKnotAndTheFreedDragonAreSaid() {
        var announcer = ProgressAnnouncer()
        _ = say(&announcer, State(gems: 3))
        #expect(say(&announcer, State(gems: 0, brewed: true)) == ["The elixir is ready"])
        // The dragon settles into its knot: counted from there, not announced.
        #expect(say(&announcer, State(gems: 0, brewed: true, crossings: 3)).isEmpty)
        #expect(say(&announcer, State(gems: 0, brewed: true, crossings: 2)) == ["%lld crossings left"])
        #expect(say(&announcer, State(gems: 0, brewed: true, crossings: 1)) == ["1 crossing left"])
        // A fit of anger tangles it more: said too, so the player knows.
        #expect(say(&announcer, State(gems: 0, brewed: true, crossings: 2)) == ["%lld crossings left"])
        #expect(say(&announcer, State(gems: 0, brewed: true, crossings: 0, free: true)) == ["The dragon is free"])
    }
}
