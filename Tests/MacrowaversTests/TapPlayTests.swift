import simd
import Testing
@testable import Macrowavers

/// Play with Taps (or no hand tracking): a tap does what the hands would, so the game can be finished without them:
/// it opens the fruit in front of the player (`OrchardViewModel.tapFocusedFruit`) and loosens the dragon's knot
/// (`UntangleViewModel.loosenKnot`).
@MainActor
struct TapFruitTests {
    private func id(of kind: FruitKind, in orchard: OrchardViewModel) -> Int {
        orchard.fruits.first { $0.kind == kind }!.id
    }

    @Test func aTapOpensEveryFruit() {
        let orchard = OrchardViewModel()
        for kind in [FruitKind.apple, .pomegranate, .orange, .pineapple] {
            orchard.focus(fruit: id(of: kind, in: orchard))
            orchard.tapFocusedFruit()
            let isOpen = switch kind {
            case .apple: orchard.appleOpening == 1
            case .pomegranate: orchard.pomegranateBurst
            case .orange: orchard.orangeOpened
            default: orchard.pineappleChopped
            }
            #expect(isOpen, "\(kind) did not open")
            orchard.back()
        }
    }

    @Test func eachTapPeelsOneStripOfTheBanana() {
        let orchard = OrchardViewModel()
        let banana = id(of: .banana, in: orchard)
        orchard.focus(fruit: banana)
        for strip in 0..<OrchardViewModel.bananaStrips {
            #expect(orchard.orbs[banana] == .sealed)
            orchard.tapFocusedFruit()
            #expect(orchard.bananaPeel.filter { $0 >= OrchardViewModel.peeledStrip }.count == strip + 1)
        }
        #expect(orchard.orbs[banana] == .revealed)
    }

    @Test func withTrackedHandsATapOpensNothing() {
        let orchard = OrchardViewModel()
        orchard.isHandTrackingAvailable = true
        orchard.focus(fruit: id(of: .apple, in: orchard))
        orchard.tapFocusedFruit()
        #expect(orchard.appleOpening == 0)
    }
}

@MainActor
struct TapKnotTests {
    /// A dragon lying tangled in front of the player.
    private func tangled() -> (UntangleViewModel, () -> Void) {
        let viewModel = UntangleViewModel(shape: .trefoil)
        let frame = { viewModel.update(deltaTime: 1.0 / 60.0, viewer: SIMD3(0, 1.15, 0),
                                       worldFromLocal: matrix_identity_float4x4,
                                       orbit: AnchoredOrbit(path: .aroundTree,
                                                            worldFromAnchor: IslandPlacement.standard.transform)) }
        frame()
        viewModel.callDragon()
        while viewModel.phase != .untangling { frame() }
        return (viewModel, frame)
    }

    @Test func tapsUntieTheKnotInAboutAsManyTapsAsItHasCrossings() {
        let (viewModel, frame) = tangled()
        let crossings = viewModel.crossingCount
        #expect(crossings == 3)
        var taps = 0
        while viewModel.phase != .free && taps < crossings + 2 {
            viewModel.loosenKnot()
            taps += 1
            for _ in 0..<Int(60 * (UntangleViewModel.loosenDuration + 1)) { frame() }
        }
        #expect(viewModel.phase == .free)
        #expect(taps <= crossings + 1)
    }

    @Test func aTapLoosensTheKnotStepByStep() {
        let (viewModel, frame) = tangled()
        let start = viewModel.nodePositions
        viewModel.loosenKnot()
        frame()
        // A glide, not a jump.
        #expect(zip(viewModel.nodePositions, start).allSatisfy { simd_distance($0, $1) < 0.03 })
        for _ in 0..<Int(60 * (UntangleViewModel.loosenDuration + 0.2)) { frame() }
        #expect(viewModel.phase == .untangling || viewModel.phase == .free)
        #expect(zip(viewModel.nodePositions, start).contains { simd_distance($0, $1) > 0.05 })
    }

    @Test func outsideThePuzzleATapLoosensNothing() {
        let viewModel = UntangleViewModel(shape: .trefoil)
        viewModel.loosenKnot()
        #expect(viewModel.phase != .untangling && viewModel.phase != .free)
    }
}
