import RealityKit
import simd
import UIKit

/// After the story's last page: out of the medallion's light, the lake world (`LakeWorld`: the lake model,
/// `LakeIsland.usdz` made from `Assets/Blender/lake-island/`, in a valley of airbrushed grass, hills and mountains)
/// lies far below in the night, and the sky's floating mountains fade away. The dragon glides down to the ground on
/// its own along a long curve, slowing to a stop on the grass by the lake; the player is asked to step off, and
/// slides off its back onto the grass beside it, standing at their own height (they can walk a few steps). The
/// dragon stays lying where it landed.
struct LakeLanding {
    /// The whole world (m), and the lake model in it, `scale` times its size; the markers in the model's space.
    let world: Entity
    let island: Entity
    let landingSpot: SIMD3<Float>
    let standSpot: SIMD3<Float>
    let lakeCentre: SIMD3<Float>
    /// The water and the leaves on it to play with once standing by the lake (nil without the water's shader).
    let play: LakePlay?

    /// The flight down (sky space): a cubic curve from where the dragon was to where the player's seat comes to rest.
    var path: [SIMD3<Float>] = []
    var flightTime: Float = 0
    /// Seconds since the landing began, and since the player stepped off (nil before).
    var elapsed: Float = 0
    var stepOffTime: Float?
    /// Where the seat rests once landed, and where the player's eyes end up standing beside the dragon (sky space).
    var seat = SIMD3<Float>(repeating: 0)
    var standing = SIMD3<Float>(repeating: 0)
    /// Whether the dragon has been left in the sky (it no longer moves with the player).
    var isDragonLeft = false

    /// How much bigger than its model the lake is (the model is ~2.6 m wide: a ~21 m meadow).
    static let scale: Float = 8
    /// Where the landing spot waits, from where the landing begins: this far ahead and this far below (m).
    static let distanceAhead: Float = 110
    static let depthBelow: Float = 32
    /// The flight down: at least this long (s), at this average speed (m/s); it slows to a stop.
    static let shortestFlight: Float = 14
    static let glideSpeed: Float = 7
    /// The light at the medallion's heart fades over this long (s) as the island appears.
    static let lightFade: Float = 3
    /// On the dragon's back, the eyes are this high above the grass (m); stepping off takes this long (s).
    static let seatHeight: Float = 1.15
    static let stepOffDuration: Float = 2.5
}

extension DragonRideSystem {
    /// The landing on the lake island, from the story's "Land" to standing on the grass.
    @MainActor
    static func landOnLakeIsland(_ state: inout DragonRideComponent, root: Entity, deltaTime: Float) {
        let step = state.story.step
        guard step == .landing || step == .landed || step == .lakeIsland else { return }
        guard var landing = state.lakeLanding else {
            // No island to land on: the story ends in the medallion's light, as before.
            state.story.endWithoutLanding()
            return
        }
        if !state.ride.isOnPath {
            begin(&landing, state: &state)
        }
        landing.elapsed += deltaTime

        // The light at the medallion's heart fades; the island comes out of it.
        let light = 1 - smoothstep(0, LakeLanding.lightFade, landing.elapsed)
        state.flash.components.set(OpacityComponent(opacity: light))
        state.flash.isEnabled = light > 0.001
        state.rush.components[ParticleEmitterComponent.self]?.mainEmitter.birthRate = 0
        let appear = smoothstep(0.5, LakeLanding.lightFade + 1, landing.elapsed)
        if appear >= 1 {
            landing.world.components.remove(OpacityComponent.self)
        } else {
            landing.world.components.set(OpacityComponent(opacity: appear))
        }
        // The sky's mountains, floating far below the ride, give way to the ground's.
        for mountain in state.scenery?.mountains ?? [] where mountain.isEnabled {
            mountain.components.set(OpacityComponent(opacity: 1 - appear))
            if appear >= 1 { mountain.isEnabled = false }
        }

        landing.play?.update(deltaTime: deltaTime)
        switch step {
        case .landing:
            let progress = min(landing.elapsed / landing.flightTime, 1)
            // Starts at the dragon's speed, slows to a stop on the grass.
            let eased = 1 - (1 - progress) * (1 - progress)
            state.ride.follow(to: bezier(landing.path, eased), deltaTime: deltaTime)
            if progress >= 1 {
                state.story.dragonLanded()
                play(.growl, from: state.mouth, sounds: state.sounds)
            }
        case .landed:
            state.ride.follow(to: landing.seat, deltaTime: deltaTime, keepsHeading: true)
        default:
            stepOff(&landing, state: &state, deltaTime: deltaTime)
            landing.play?.activate()
        }
        state.lakeLanding = landing
    }

    /// Places the world ahead and below, turned so that the lake lies ahead of the landing, and sets the flight down.
    @MainActor
    private static func begin(_ landing: inout LakeLanding, state: inout DragonRideComponent) {
        let ride = state.ride
        var ahead = SIMD3(ride.forward.x, 0, ride.forward.z)
        ahead = simd_length(ahead) > 0.01 ? simd_normalize(ahead) : SIMD3(0, 0, -1)
        let scale = LakeLanding.scale
        // The island turned so its lake lies straight ahead of the landing spot, seen from where the dragon comes.
        let towardsLake = landing.lakeCentre - landing.landingSpot
        let modelHeading = atan2(-towardsLake.x, -towardsLake.z)
        let skyHeading = atan2(-ahead.x, -ahead.z)
        let turn = simd_quatf(angle: skyHeading - modelHeading, axis: SIMD3(0, 1, 0))
        let ground = ride.position + ahead * LakeLanding.distanceAhead - SIMD3(0, LakeLanding.depthBelow, 0)
        landing.world.orientation = turn
        landing.world.position = ground - turn.act(landing.landingSpot * scale)
        landing.world.isEnabled = true

        landing.seat = ground + SIMD3(0, LakeLanding.seatHeight, 0)
        // Standing beside the dragon, the eyes at the player's own height above the grass: the real floor is the
        // meadow's grass (the ride space's origin is at their eyes, `eyeHeight` above the floor).
        landing.standing = landing.world.position + turn.act(landing.standSpot * scale)
            + SIMD3(0, state.eyeHeight, 0)
        // A gentle curve: on along the dragon's flight, then down, gliding in over the meadow towards the lake.
        let start = ride.position
        let span = simd_distance(start, landing.seat)
        landing.path = [start, start + ride.forward * span * 0.35,
                        landing.seat - ahead * span * 0.4 + SIMD3(0, 6, 0), landing.seat]
        landing.flightTime = max(LakeLanding.shortestFlight, span / LakeLanding.glideSpeed)
        landing.elapsed = 0
        state.ride.destination = nil
        state.ride.isOnPath = true
    }

    /// Off the dragon's back: the dragon stays where it lies (it no longer moves with the player), and the player
    /// slides off sideways onto the grass, a small hop up and down, the view kept level and facing the same way.
    @MainActor
    private static func stepOff(_ landing: inout LakeLanding, state: inout DragonRideComponent, deltaTime: Float) {
        if !landing.isDragonLeft {
            state.dragon.setParent(state.sky, preservingWorldTransform: true)
            landing.isDragonLeft = true
            landing.stepOffTime = 0
        }
        let time = (landing.stepOffTime ?? 0) + deltaTime
        landing.stepOffTime = time
        let progress = smoothstep(0, LakeLanding.stepOffDuration, time)
        let hop = SIMD3<Float>(0, 0.25 * sin(.pi * progress), 0)
        state.ride.follow(to: simd_mix(landing.seat, landing.standing, SIMD3(repeating: progress)) + hop,
                          deltaTime: deltaTime, keepsHeading: true)
    }

    private static func bezier(_ points: [SIMD3<Float>], _ amount: Float) -> SIMD3<Float> {
        guard points.count == 4 else { return points.last ?? .zero }
        let (t, u) = (amount, 1 - amount) // swiftlint:disable:this identifier_name
        return u * u * u * points[0] + 3 * u * u * t * points[1] + 3 * u * t * t * points[2] + t * t * t * points[3]
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let amount = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return amount * amount * (3 - 2 * amount)
    }
}

// MARK: - Building

extension DragonRideSceneBuilder {
    static let lakeIslandAssetName = "LakeIsland"

    /// The lake world, hidden in the sky until the landing. nil without the lake model or its markers.
    @MainActor
    static func makeLakeLanding(sky: Entity, airbrush: RideAirbrush?) async -> LakeLanding? {
        guard let model = try? await Entity(named: lakeIslandAssetName, in: .main) else {
            print("⚠️ \(lakeIslandAssetName).usdz not found: the story ends in the medallion's light")
            return nil
        }
        let world = LakeWorld(model: model, airbrush: airbrush)
        func marker(_ name: String) -> SIMD3<Float>? {
            model.findEntity(named: name)?.position(relativeTo: world.island)
        }
        // The spot found clear on the grass; the model's own markers without it.
        let spots = world.spots
        guard let landingSpot = spots?.landing ?? marker("LandingSpot"),
              let standSpot = spots?.stand ?? marker("StandSpot"),
              let lakeCentre = spots?.lakeCentre ?? marker("LakeCentre") else {
            print("⚠️ \(lakeIslandAssetName).usdz has no landing markers: the story ends in the medallion's light")
            return nil
        }
        // A moon for the water (its materials are lit, unlike the airbrush).
        let sun = Entity()
        sun.components.set(DirectionalLightComponent(color: .white, intensity: 2500))
        sun.orientation = simd_quatf(angle: -.pi / 3.2, axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: .pi / 5, axis: SIMD3(0, 1, 0))
        world.root.addChild(sun)
        world.root.isEnabled = false
        world.root.components.set(OpacityComponent(opacity: 0))
        sky.addChild(world.root)
        var play: LakePlay?
        if let (lake, water) = await LakeWater.dress(world), let shore = world.shore {
            LakeTouchComponent.registerComponent()
            play = await LakePlay(world: world, shore: shore, lake: lake, water: water,
                                  splash: await GameAudio.load("ElixirMix"), chime: await GameAudio.load("ElixirBrewed"))
        }
        return LakeLanding(world: world.root, island: world.island, landingSpot: landingSpot, standSpot: standSpot,
                           lakeCentre: lakeCentre, play: play)
    }
}
