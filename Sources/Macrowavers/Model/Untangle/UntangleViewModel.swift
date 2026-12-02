import Foundation
import Observation
import simd

/// View model of the dragon's story: captive on the island, soothed by the artifact, untangled, free.
/// Exposes to the views the state to show and the player's actions; it knows neither RealityKit nor SwiftUI.
@MainActor
@Observable
final class UntangleViewModel {
    enum ImmersiveSpaceState {
        case closed
        case inTransition
        case open
    }

    // MARK: - State for the views

    var immersiveSpaceState = ImmersiveSpaceState.closed
    /// The immersive space has built its world (island, dragon, fruit: a few seconds after it opens). Until then the
    /// launch window stays, with a spinner, so the player never waits in front of nothing.
    var isWorldLoaded = false
    /// Current chapter of the story.
    private(set) var phase = DragonPhase.captive
    private(set) var crossingCount = 0
    var isSolved: Bool { phase == .free }
    private(set) var mood = DragonMood.calm
    /// 0...1: the dragon is about to thrash.
    private(set) var restlessness: Float = 0
    /// 0...1: how taut the body is while the player pulls.
    private(set) var strain: Float = 0
    private(set) var placement = PlayAreaPlacement.seated
    /// Move in progress during a fit of anger (nil = none).
    private(set) var action: DragonAction?
    /// Placement and rotation of the island (the player spins it).
    private(set) var islandPlacement = IslandPlacement.standard
    /// Which hand holds which node (from the manipulation events).
    private(set) var handGrabs = HandGrabs()

    /// The caption of the dragon's last sound (`SoundCaptionView`), until it fades (`clearSoundCaption`).
    private(set) var soundCaption: SoundCaption?
    @ObservationIgnored private var soundCaptionCount = 0

    // MARK: - Model

    @ObservationIgnored private(set) var simulation: TangleSimulation
    @ObservationIgnored let shape: TangleShape
    @ObservationIgnored private let behavior: DragonBehavior
    /// Nodes held by the player (one per hand).
    @ObservationIgnored private(set) var userGrabbedNodes: Set<Int> = []
    /// Grab order: the head looks at the first grabbed node.
    @ObservationIgnored private var grabOrder: [Int] = []
    @ObservationIgnored private var untangledTime: Float = 0
    /// The dragon must stay free for a moment, with its body released, before the win is declared.
    @ObservationIgnored private let solveDelay: Float = 0.6
    /// Play with Taps (or no hand tracking): the knot is tapped loose instead of grabbed (`loosenKnot`).
    @ObservationIgnored var tapsOnly = false
    /// Play with Taps: how long a tap's loosening of the knot takes (s), and the glide in progress (`loosenKnot`).
    static let loosenDuration: Float = 1.2
    @ObservationIgnored private var loosening: Loosening?

    /// A tap's glide of the body from its knot to a looser shape (`loosenKnot`).
    private struct Loosening {
        let from: [SIMD3<Float>]
        let to: [SIMD3<Float>]
        var time: Float = 0
    }
    /// Crossing points, updated every frame (not observed: only RealityKit reads them).
    @ObservationIgnored private(set) var crossingPoints: [SIMD3<Float>] = []
    /// Progress (0...1) of `action`, updated every frame: only RealityKit reads it.
    var actionProgress: Float { behavior.actionProgress }
    /// Game time, for the animations.
    @ObservationIgnored private(set) var time: Float = 0
    /// The flying dragon (around the tree, towards the player, while settling, free), in scene space.
    /// `nil` while it lies in the play area: then the simulation is drawn.
    @ObservationIgnored private var flight: DragonFlight?
    /// Just settled, the body blends smoothly from the flight's shape to the simulated one.
    @ObservationIgnored private var settleFrom: [SIMD3<Float>]?
    @ObservationIgnored private var settleTime: Float = 0
    @ObservationIgnored private let settleDuration: Float = 0.5
    /// From the dragon's space (play area) to scene space, updated every frame.
    @ObservationIgnored private var worldFromLocal = matrix_identity_float4x4
    /// Last known position of the player's eyes (scene space).
    @ObservationIgnored private var viewer = SIMD3<Float>(0, 1.15, 0)
    /// Strain filtered over time: the dragon's reaction to a pull builds up and fades, it never flickers.
    @ObservationIgnored private var smoothedStrain: Float = 0
    /// How fast `strain` follows the body's tension (1/s).
    @ObservationIgnored private let strainResponsiveness: Float = 6
    /// Space `flight` works in, towards the scene: the tree (the island's anchor) while the dragon is
    /// captive, so it turns and bobs with the island; the identity when it flies in the scene.
    @ObservationIgnored private var worldFromFlight = matrix_identity_float4x4
    /// Angry, it circles the tree faster.
    @ObservationIgnored private let alertedOrbitSpeed: Float = 1.6
    /// How long the dragon stays angry after being tapped, before calming down around the tree again.
    @ObservationIgnored let alertDuration: Float = 3
    @ObservationIgnored private var alertedTime: Float = 0

    init(shape: TangleShape = .trefoil,
         config: TangleConfig = TangleConfig(),
         difficulty: DifficultySettings = DifficultySettings()) {
        self.shape = shape
        simulation = TangleSimulation(config: config, positions: shape.positions(config: config))
        behavior = DragonBehavior(settings: difficulty)
    }

    var config: TangleConfig { simulation.config }
    /// Positions of the simulation (the puzzle), in the dragon's space.
    var nodePositions: [SIMD3<Float>] { simulation.positions }
    /// Positions to draw, in the dragon's space: the simulation or, while flying, the flight.
    var displayPositions: [SIMD3<Float>] {
        guard let flight else {
            let body = simulation.interpolatedPositions
            guard let settleFrom else { return body }
            let amount = settleTime / settleDuration
            let blend = amount * amount * (3 - 2 * amount)
            return zip(settleFrom, body).map { simd_mix($0, $1, SIMD3(repeating: blend)) }
        }
        let localFromFlight = worldFromLocal.inverse * worldFromFlight
        return flight.positions.map { Self.transform($0, by: localFromFlight) }
    }
    /// 0 or 1: invisible until it has a place to be (on the island, before the island is known).
    var dragonOpacity: Float { flight == nil && phase.isOnIsland ? 0 : 1 }
    var flightManeuver: DragonFlight.Maneuver? { flight?.maneuver }
    var flightProgress: Float { flight?.maneuverProgress ?? 0 }
    /// Velocity of the flying head, in the dragon's space.
    var flightVelocity: SIMD3<Float> {
        guard let flight else { return .zero }
        let direction = worldFromLocal.inverse * worldFromFlight * SIMD4(flight.velocity, 0)
        return SIMD3(direction.x, direction.y, direction.z)
    }
    /// Node dragged by the player (not by the dragon) that the head looks at: never the head itself, when the player
    /// holds it.
    var lookedAtNodeIndex: Int? { grabOrder.first { $0 != 0 } }

    // MARK: - Sound captions

    /// The dragon made `sound`, `direction` from where the player was looking (nil: in view).
    func heard(_ sound: DragonSound, from direction: CaptionDirection?) {
        soundCaptionCount += 1
        soundCaption = SoundCaption(sound: sound, direction: direction, id: soundCaptionCount)
    }

    /// `caption` has been read: it goes, unless a newer one has taken its place.
    func clearSoundCaption(_ caption: SoundCaption) {
        if soundCaption == caption { soundCaption = nil }
    }

    // MARK: - Dragon actions

    /// The player taps the dragon circling the tree: it gets angry (glares, growls, snorts smoke) for
    /// `alertDuration` seconds, then calms down and keeps circling. Only the elixir brings it down (`callDragon`).
    func tapDragon() {
        if phase == .untangling && tapsOnly {
            loosenKnot()
            return
        }
        guard phase == .captive else { return }
        phase = .alerted
        alertedTime = 0
        refreshMood()
    }

    /// The elixir is on its way to the dragon: it slows down to a stop on its path around the tree and lifts its
    /// head to receive it (`DragonFlight.Maneuver.hold`); calm again if it was angry. `callDragon()` takes it from
    /// there once the elixir is poured.
    func receiveElixir() {
        guard phase.isOnIsland, phase != .receivingElixir, let flight else { return }
        flight.perform([.hold], viewer: Self.transform(viewer, by: worldFromFlight.inverse))
        phase = .receivingElixir
        refreshMood()
    }

    /// The dragon leaves the tree: flies to the player, stops to look at them, then settles in front of
    /// them, tangling itself up. Called once the elixir is poured over it.
    func callDragon() {
        guard phase.isOnIsland, let flight else { return }
        resetPuzzle()
        // From the island's space to the scene's: from now on it flies free of the island.
        flight.transform(by: worldFromFlight)
        worldFromFlight = matrix_identity_float4x4
        flight.landingKnot = simulation.positions.map { Self.transform($0, by: worldFromLocal) }
        flight.perform([.approach, .land], viewer: viewer)
        phase = .approaching
        refreshMood()
    }

    /// Restarts the tangle (same initial knot), staying in the mini-game.
    func restartPuzzle() {
        guard phase == .untangling else { return }
        resetPuzzle()
        refreshCrossings()
        refreshMood()
    }

    /// Restarts the dragon's scene: captive around the tree again (the island stays as it is).
    func restartScene() {
        resetPuzzle()
        phase = .captive
        flight = nil
        worldFromFlight = matrix_identity_float4x4
        crossingPoints = []
        if crossingCount != 0 { crossingCount = 0 }
        refreshMood()
    }

    /// Restarts the whole game: dragon scene, island and play area back as at launch.
    func resetGame() {
        restartScene()
        islandPlacement = .standard
        placement = .seated
    }

    private func resetPuzzle() {
        simulation = TangleSimulation(config: config, positions: shape.positions(config: config))
        behavior.reset()
        userGrabbedNodes = []
        grabOrder = []
        loosening = nil
        untangledTime = 0
        restlessness = 0
        settleFrom = nil
        if handGrabs != HandGrabs() { handGrabs.reset() }
        smoothedStrain = 0
        if strain != 0 { strain = 0 }
    }

    /// Can be called several times with different nodes: each hand holds its own node.
    func grab(node index: Int) {
        guard phase == .untangling, !userGrabbedNodes.contains(index) else { return }
        // If the dragon is thrashing, the player wins.
        behavior.interrupt(simulation)
        guard simulation.grab(index) else { return }
        userGrabbedNodes.insert(index)
        grabOrder.append(index)
    }

    /// `point` is in the dragon's local space (the plane it lies on is y = 0, y > 0 is above).
    func drag(node index: Int, to point: SIMD3<Float>) {
        guard userGrabbedNodes.contains(index) else { return }
        simulation.drag(index, to: point)
    }

    /// Play with Taps (or no hand tracking): a tap on the tangled dragon loosens its knot a step. The body glides
    /// (`loosenDuration`) a share of the way to an untied ring, one share per crossing left: a three-crossing knot
    /// comes undone in about three taps. A fit of anger in progress stops, as when a hand grabs it; the next fits
    /// still come if the player waits.
    func loosenKnot() {
        guard phase == .untangling, loosening == nil, userGrabbedNodes.isEmpty else { return }
        behavior.interrupt(simulation)
        let from = simulation.positions
        let ring = TangleShape.loop.positions(config: config)
        let share = 1 / Float(max(crossingCount, 1))
        loosening = Loosening(from: from, to: zip(from, ring).map { $0 + ($1 - $0) * share })
    }

    func release(node index: Int) {
        guard userGrabbedNodes.remove(index) != nil else { return }
        simulation.release(index)
        grabOrder.removeAll { $0 == index }
    }

    // MARK: - Island actions

    /// The island turns around the trunk; the captive dragon turns with it.
    func rotateIsland(by angle: Float) {
        setIslandYaw(islandPlacement.yaw + angle)
    }

    func setIslandYaw(_ yaw: Float) {
        // Stays between -π and π: the view eases towards the closest angle.
        islandPlacement.yaw = atan2(sin(yaw), cos(yaw))
    }

    /// The player carries the island by its grab bar, like a window: where it stands and the way it faces
    /// (see `IslandPlacement.carried`). While the dragon is still on the island, the play area where it will coil
    /// moves with it, between the player (`viewer`, scene space) and the island; once it has been called its knot is
    /// already decided (`callDragon`), so the play area stays.
    func moveIsland(to placement: IslandPlacement, viewer: SIMD3<Float>) {
        guard placement != islandPlacement else { return }
        islandPlacement.position = placement.position
        setIslandYaw(placement.yaw)
        guard phase.isOnIsland else { return }
        let playArea = self.placement.facing(island: islandPlacement, viewer: viewer)
        if playArea != self.placement { self.placement = playArea }
    }

    func resetIslandRotation() {
        islandPlacement.yaw = IslandPlacement.standard.yaw
    }

    // MARK: - Play area actions

    func setTilt(_ tilt: Float) {
        placement.tilt = min(max(tilt, PlayAreaPlacement.tiltRange.lowerBound), PlayAreaPlacement.tiltRange.upperBound)
    }

    // MARK: - Game loop

    /// Called every frame by the `DragonBodySystem`.
    /// - Parameters:
    ///   - viewer: the player's eyes in scene space (the flying dragon circles them).
    ///   - worldFromLocal: transform from the dragon's space to the scene's.
    ///   - orbit: path around the tree and where the tree is in the scene (nil = no island).
    func update(deltaTime: Float, viewer: SIMD3<Float>, worldFromLocal: float4x4, orbit: AnchoredOrbit?) {
        time += deltaTime
        self.worldFromLocal = worldFromLocal
        self.viewer = viewer

        switch phase {
        case .captive, .alerted, .receivingElixir, .approaching, .landing:
            updateJourney(deltaTime: deltaTime, orbit: orbit)
        case .untangling:
            updatePuzzle(deltaTime: deltaTime)
        case .free:
            // Free: it stays in the play area, celebrating while it speaks to the player (the ride takes over
            // from there).
            simulation.step(deltaTime: deltaTime)
        }
    }

    /// From the tree to the play area: the flight follows the script decided when the dragon is called.
    private func updateJourney(deltaTime: Float, orbit: AnchoredOrbit?) {
        let onIsland = phase.isOnIsland
        if flight == nil {
            // The dragon is born around the tree as soon as the island is known. It flies in the tree's space,
            // where the body (same length in the scene) measures 1/scale.
            guard let orbit else { return }
            flight = DragonFlight.captive(on: anchorPath(orbit), nodeCount: config.nodeCount,
                                          segmentLength: config.segmentLength / orbit.scale)
        }
        guard let flight else { return }
        if onIsland, let orbit {
            worldFromFlight = orbit.worldFromAnchor
            flight.orbit = anchorPath(orbit)
        }
        flight.update(deltaTime: deltaTime, viewer: Self.transform(viewer, by: worldFromFlight.inverse))

        if phase == .alerted {
            alertedTime += deltaTime
            if alertedTime >= alertDuration {
                phase = .captive
                refreshMood()
            }
        }

        if phase == .approaching && flight.maneuver == .land { phase = .landing }
        if flight.isFinished {
            // Settled: from now on the simulation moves it (the tangle is the one it just traced).
            settleFrom = displayPositions
            settleTime = 0
            self.flight = nil
            phase = .untangling
            refreshCrossings()
            refreshMood()
        }
    }

    private func updatePuzzle(deltaTime: Float) {
        if settleFrom != nil {
            settleTime += deltaTime
            if settleTime >= settleDuration { settleFrom = nil }
        }
        if var glide = loosening {
            // A tap's loosening (`loosenKnot`): the body glides to its looser shape, the simulation resting.
            glide.time += deltaTime
            let amount = Elixir.smoothstep(from: 0, to: 1, min(glide.time / Self.loosenDuration, 1))
            simulation = TangleSimulation(config: config,
                                          positions: zip(glide.from, glide.to).map { $0 + ($1 - $0) * amount })
            loosening = glide.time >= Self.loosenDuration ? nil : glide
        } else {
            behavior.update(deltaTime: deltaTime, crossings: crossingCount,
                            userIsGrabbing: !userGrabbedNodes.isEmpty, simulation: simulation)
            simulation.step(deltaTime: deltaTime)
        }
        refreshCrossings()

        let rawStrain = max(0, min(1, (simulation.tension - 1) / (config.maxTension - 1)))
        smoothedStrain += (rawStrain - smoothedStrain) * (1 - exp(-deltaTime * strainResponsiveness))
        let newStrain = smoothedStrain < 0.01 ? 0 : smoothedStrain
        if abs(newStrain - strain) > 0.05 || (newStrain == 0 && strain != 0) { strain = newStrain }
        if abs(behavior.restlessness - restlessness) > 0.02 || behavior.restlessness == 0 && restlessness != 0 {
            restlessness = behavior.restlessness
        }

        if crossingCount == 0 && !simulation.hasGrabs && loosening == nil {
            untangledTime += deltaTime
            if untangledTime >= solveDelay {
                phase = .free
                crossingPoints = []
            }
        } else {
            untangledTime = 0
        }
        refreshMood()
    }

    /// Path in the tree's space; the speed is in m/s in the scene, so it is divided by the scale.
    private func anchorPath(_ orbit: AnchoredOrbit) -> OrbitPath {
        var path = orbit.path
        path.speed = path.speed / orbit.scale * (phase == .alerted ? alertedOrbitSpeed : 1)
        return path
    }

    private static func transform(_ point: SIMD3<Float>, by matrix: float4x4) -> SIMD3<Float> {
        let result = matrix * SIMD4(point, 1)
        return SIMD3(result.x, result.y, result.z)
    }

    private func refreshMood() {
        let newMood: DragonMood = if isSolved {
            .free
        } else if phase == .alerted {
            .restless
        } else if phase != .untangling {
            .calm
        } else if behavior.isWriggling {
            .wriggling
        } else if !userGrabbedNodes.isEmpty {
            .annoyed
        } else if behavior.restlessness > 0 {
            .restless
        } else {
            .calm
        }
        if newMood != mood { mood = newMood }
        if behavior.currentAction != action { action = behavior.currentAction }
    }

    private func refreshCrossings() {
        let crossings = simulation.crossings()
        // The markers on the body as it is drawn (between two ticks), the count on the simulated one.
        crossingPoints = simulation.drawnCrossings().map(\.position)
        // Assign only when it changes, so the views are not invalidated every frame.
        if crossings.count != crossingCount { crossingCount = crossings.count }
    }
}

// MARK: - Hands (manipulation events)

extension UntangleViewModel {
    /// One or two hands started holding a node (each node has its own manipulation: one per hand).
    func manipulationBegan(node index: Int, hands: Set<HandGrabs.Hand>) {
        apply(handGrabs.began(node: index, hands: hands))
    }

    /// The node passed from one hand to the other, or a second hand joined or left.
    func manipulationHandedOff(node index: Int, to hands: Set<HandGrabs.Hand>) {
        apply(handGrabs.handedOff(node: index, to: hands))
    }

    func manipulationReleased(node index: Int) {
        apply(handGrabs.released(node: index))
    }

    func manipulationEnded(node index: Int) {
        apply(handGrabs.ended(node: index))
    }

    private func apply(_ changes: [HandGrabs.Change]) {
        for change in changes {
            switch change {
            case .grab(let index): grab(node: index)
            case .release(let index): release(node: index)
            }
        }
    }
}
