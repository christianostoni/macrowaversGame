import RealityKit
import simd

/// What the player can do with the lake once they stand by it: pinch the water and rings of ripples spread from there
/// (`LakeWater`'s shader draws them); pinch a lily pad (or the flowers floating on the water) and drag it, and it
/// glides over the water, drifts on once let go, bumps into the other leaves and the shore, and leaves ripples behind
/// it. The leaves bob on the water all the while.
@MainActor
final class LakePlay {
    /// A leaf or flower afloat (`root` space, m): where it is, how fast it goes, how big it is, how it spins and bobs.
    struct Floater {
        let entity: Entity
        let height: Float
        let radius: Float
        var place: SIMD2<Float>
        var velocity = SIMD2<Float>(repeating: 0)
        /// How fast it turns (rad/s).
        var spin: Float = 0
        let phase: Float
        /// A dip into the water, from a tap or a bump (1: just hit), dying away.
        var dip: Float = 0
        /// While dragged: where the drag started (the floater's place) and where it is led.
        var grabbedAt: SIMD2<Float>?
        var target: SIMD2<Float>?
        /// How far it has glided since its last ripple (m).
        var travelled: Float = 0
    }

    /// A ring of ripples (`root` space, m): its middle, its age (s) and how strong it began.
    struct Ripple {
        var centre: SIMD2<Float>
        var age: Float
        var strength: Float
    }

    /// The shader's rings (`make_water_material.py`'s `RIPPLE_SLOTS`), how long one lasts (s), how strong a tap's
    /// and a leaf's are (the water's tilt), and how far a moving leaf goes between two of its ripples (m).
    static let rippleSlots = 4
    static let rippleLife: Float = 4
    static let tapStrength: Float = 0.55
    static let wakeStrength: Float = 0.3
    static let wakeSpacing: Float = 0.7
    /// Stirring the water with a drag: a ring every this far (m).
    static let stirSpacing: Float = 0.4
    /// The leaves: how fast they slow down (1/s), how fast at most they go once let go (m/s), how closely they
    /// follow a drag (1/s), how far from where the grass meets the water they keep (m), how they bob (m, rad/s).
    static let drag: Float = 0.7
    static let fastest: Float = 2
    static let follow: Float = 7
    static let shoreRoom: Float = 0.3
    static let bobHeight: Float = 0.02
    static let bobSpeed: Float = 1.3
    /// The leaves taken off the model to float, by the start of their name; flowers float on the leaf they sit on.
    static let leafNames = ["LilyPad_"]
    static let flowerNames = ["Lotus_", "WaterFlower_"]

    let root: Entity
    let shore: LakeWorld.Shore
    private(set) var floaters: [Floater] = []
    private var ripples: [Ripple] = []
    private var lake: ShaderGraphMaterial
    private let water: [Entity]
    private var isActive = false
    private(set) var time: Float = 0
    /// The koi and the shells with their pearls (`LakeCreatures.swift`), and their sounds.
    var fish: [Fish] = []
    var shells: [Shell] = []
    var nextLeap: Float = 3
    var leapNear: SIMD2<Float>?
    /// The foam boiling where the waterfall lands, and its mist (`LakeCreatures.swift`).
    var foam: [Foam] = []
    let splash: AudioFileResource?
    let chime: AudioFileResource?
    /// Where the last stirring ring was made (`root` space).
    private var lastStir: SIMD2<Float>?
    /// Whether the shader's rings were left all still (nothing to write until a new one).
    private var isStill = true

    /// Takes the model's lily pads and floating flowers out of it to float (each with the flowers on it) and makes
    /// them and the water touchable (taking pinches once `activate`d).
    init(world: LakeWorld, shore: LakeWorld.Shore, lake: ShaderGraphMaterial, water: [Entity],
         splash: AudioFileResource?, chime: AudioFileResource?) async {
        root = world.root
        self.shore = shore
        self.lake = lake
        self.water = water
        self.splash = splash
        self.chime = chime
        floaters = Self.makeFloaters(in: world, shore: shore)
        fish = Self.makeFish(root: world.root)
        shells = Self.makeShells(in: world, water: shore.water)
        foam = Self.makeFoam(in: world)
        for (index, floater) in floaters.enumerated() {
            let bounds = floater.entity.visualBounds(relativeTo: floater.entity)
            let size = SIMD3(bounds.extents.x, max(bounds.extents.y, 0.3), bounds.extents.z)
            floater.entity.components.set(CollisionComponent(shapes: [
                ShapeResource.generateBox(size: size).offsetBy(translation: bounds.center),
            ]))
            floater.entity.components.set(LakeTouchComponent(play: self, floater: index))
        }
        for piece in water {
            guard let mesh = piece.components[ModelComponent.self]?.mesh,
                  let shape = try? await ShapeResource.generateConvex(from: mesh) else { continue }
            piece.components.set(CollisionComponent(shapes: [shape]))
            piece.components.set(LakeTouchComponent(play: self, floater: nil))
        }
    }

    // MARK: - Touch

    /// Once the player stands by the lake: the water and the leaves take their pinches.
    func activate() {
        guard !isActive else { return }
        isActive = true
        for entity in floaters.map(\.entity) + water {
            entity.components.set(InputTargetComponent())
            entity.components.set(HoverEffectComponent())
        }
    }

    /// A pinch on the water or a leaf (`point`: scene space).
    func tap(at point: SIMD3<Float>, floater index: Int?) {
        if let index {
            floaters[index].dip = 1
            addRipple(at: floaters[index].place, strength: Self.tapStrength)
        } else {
            let place = level(point)
            if !openShell(near: place) { addRipple(at: place, strength: Self.tapStrength) }
            callFish(near: place)
        }
    }

    /// A drag on a leaf leads it; on the water, it stirs rings along its way (`from`, `to`: scene space).
    func drag(floater index: Int?, from start: SIMD3<Float>, to point: SIMD3<Float>) {
        guard let index else {
            let place = level(point)
            if lastStir.map({ simd_distance($0, place) > Self.stirSpacing }) ?? true {
                addRipple(at: place, strength: Self.tapStrength * 0.7)
                lastStir = place
            }
            return
        }
        if floaters[index].grabbedAt == nil {
            floaters[index].grabbedAt = floaters[index].place
            floaters[index].dip = 0.6
        }
        floaters[index].target = (floaters[index].grabbedAt ?? floaters[index].place) + level(point) - level(start)
    }

    /// The drag let go: a leaf glides on.
    func release(floater index: Int?) {
        lastStir = nil
        guard let index else { return }
        floaters[index].grabbedAt = nil
        floaters[index].target = nil
        let speed = simd_length(floaters[index].velocity)
        if speed > Self.fastest { floaters[index].velocity *= Self.fastest / speed }
    }

    // MARK: - Frame

    func update(deltaTime: Float) {
        time += deltaTime
        moveFloaters(deltaTime: deltaTime)
        leapFish(deltaTime: deltaTime)
        playShells(deltaTime: deltaTime)
        churnFoam()
        drawRipples(deltaTime: deltaTime)
    }

    private func moveFloaters(deltaTime: Float) {
        for index in floaters.indices {
            var floater = floaters[index]
            if let target = floater.target {
                floater.velocity = (target - floater.place) * min(Self.follow, 1 / max(deltaTime, 0.001))
            } else {
                floater.velocity *= exp(-Self.drag * deltaTime)
            }
            let step = floater.velocity * deltaTime
            floater.place += step
            // It turns slowly as it glides (rad/s), one way or the other.
            let turning = simd_length(floater.velocity) * 0.35 * (index.isMultiple(of: 2) ? 1 : -1)
            floater.spin += (turning - floater.spin) * min(2 * deltaTime, 1)
            // A wake behind it as it goes.
            floater.travelled += simd_length(step)
            if floater.travelled > Self.wakeSpacing {
                floater.travelled = 0
                let speed = min(simd_length(floater.velocity) / Self.fastest, 1)
                if speed > 0.1 { addRipple(at: floater.place, strength: Self.wakeStrength * speed) }
            }
            keepOnWater(&floater)
            floaters[index] = floater
        }
        separateFloaters()
        for floater in floaters {
            let bob = Self.bobHeight * sin(time * Self.bobSpeed + floater.phase)
                - 0.06 * floater.dip * cos(time * 9)
            floater.entity.position = SIMD3(floater.place.x, floater.height + bob, floater.place.y)
            floater.entity.orientation = simd_quatf(angle: floater.spin * deltaTime, axis: SIMD3(0, 1, 0))
                * floater.entity.orientation
        }
        for index in floaters.indices {
            floaters[index].dip *= exp(-2.5 * deltaTime)
        }
    }

    /// Back on the water when it reaches the shore, bouncing off it.
    private func keepOnWater(_ floater: inout Floater) {
        let offset = floater.place - shore.centre
        let distance = simd_length(offset)
        let room = shore.waterline(towards: floater.place) - floater.radius - Self.shoreRoom
        guard distance > max(room, 0.1), distance > 0.0001 else { return }
        let outwards = offset / distance
        floater.place = shore.centre + outwards * max(room, 0.1)
        let along = simd_dot(floater.velocity, outwards)
        if along > 0 {
            floater.velocity -= outwards * along * 1.6
            floater.dip = max(floater.dip, min(along, 1) * 0.5)
        }
    }

    /// Leaves that run into each other push apart and trade their speeds along the way they met.
    private func separateFloaters() {
        for first in floaters.indices {
            for second in floaters.indices where second > first {
                let offset = floaters[second].place - floaters[first].place
                let distance = simd_length(offset)
                let room = floaters[first].radius + floaters[second].radius
                guard distance < room else { continue }
                let normal = distance > 0.0001 ? offset / distance : SIMD2(1, 0)
                let push = (room - distance) / 2
                floaters[first].place -= normal * push
                floaters[second].place += normal * push
                let closing = simd_dot(floaters[first].velocity - floaters[second].velocity, normal)
                guard closing > 0 else { continue }
                floaters[first].velocity -= normal * closing * 0.9
                floaters[second].velocity += normal * closing * 0.9
                floaters[first].dip = max(floaters[first].dip, min(closing, 1) * 0.4)
                floaters[second].dip = max(floaters[second].dip, min(closing, 1) * 0.4)
            }
        }
    }

    // MARK: - Ripples

    func addRipple(at place: SIMD2<Float>, strength: Float) {
        if ripples.count >= Self.rippleSlots, let oldest = ripples.indices.max(by: { ripples[$0].age < ripples[$1].age }) {
            ripples.remove(at: oldest)
        }
        ripples.append(Ripple(centre: place, age: 0, strength: strength))
    }

    /// Ages the rings and hands them to the water's shader (world space), fading as they spread.
    private func drawRipples(deltaTime: Float) {
        for index in ripples.indices { ripples[index].age += deltaTime }
        ripples.removeAll { $0.age > Self.rippleLife }
        guard !(ripples.isEmpty && isStill) else { return }
        for slot in 0..<Self.rippleSlots {
            var value = SIMD4<Float>(repeating: 0)
            if slot < ripples.count {
                let ripple = ripples[slot]
                let centre = root.convert(position: SIMD3(ripple.centre.x, shore.water, ripple.centre.y), to: nil)
                let fade = 1 - ripple.age / Self.rippleLife
                value = SIMD4(centre.x, centre.z, ripple.age, ripple.strength * fade * fade)
            }
            try? lake.setParameter(name: "Ripple\(slot)", value: .simd4Float(value))
        }
        isStill = ripples.isEmpty
        for piece in water {
            guard var model = piece.components[ModelComponent.self] else { continue }
            model.materials = model.materials.map { _ in lake }
            piece.components.set(model)
        }
    }

    /// A scene point, on the water's level in `root` space.
    private func level(_ point: SIMD3<Float>) -> SIMD2<Float> {
        let local = root.convert(position: point, from: nil)
        return SIMD2(local.x, local.z)
    }

    // MARK: - Building

    /// Each lily pad, with the flowers sitting on it, under its own floating entity in `root` (at the water's
    /// level, its middle); a flower on no leaf floats on its own.
    private static func makeFloaters(in world: LakeWorld, shore: LakeWorld.Shore) -> [Floater] {
        // The pieces by their group: "LilyPad_3", "Lotus_1" (its petals "Lotus_1_1"...).
        var groups: [String: [Entity]] = [:]
        LakeWorld.visit(world.island) { entity in
            guard entity.components[ModelComponent.self] != nil || !entity.children.isEmpty,
                  let prefix = (leafNames + flowerNames).first(where: entity.name.hasPrefix) else { return }
            // The pieces themselves, not the meshes inside them.
            if let parent = entity.parent, (leafNames + flowerNames).contains(where: parent.name.hasPrefix) { return }
            let number = entity.name.dropFirst(prefix.count).split(separator: "_").first.map(String.init) ?? ""
            groups[prefix + number, default: []].append(entity)
        }
        func footprint(_ pieces: [Entity]) -> (centre: SIMD2<Float>, radius: Float) {
            var bounds = BoundingBox.empty
            for piece in pieces { bounds = bounds.union(piece.visualBounds(relativeTo: world.root)) }
            return (SIMD2(bounds.center.x, bounds.center.z), max(bounds.extents.x, bounds.extents.z) / 2)
        }
        let leaves = groups.filter { key, _ in leafNames.contains(where: key.hasPrefix) }
        var floating = leaves.mapValues { $0 }
        for (key, pieces) in groups where !leaves.keys.contains(key) {
            let (centre, _) = footprint(pieces)
            let nearest = leaves.min { first, second in
                simd_distance(footprint(first.value).centre, centre) < simd_distance(footprint(second.value).centre, centre)
            }
            if let nearest, simd_distance(footprint(nearest.value).centre, centre) < footprint(nearest.value).radius {
                floating[nearest.key, default: []] += pieces
            } else {
                floating[key] = pieces
            }
        }
        var random = SeededRandom(seed: 77)
        return floating.keys.sorted().compactMap { key in
            guard let pieces = floating[key] else { return nil }
            let (centre, radius) = footprint(pieces)
            let holder = Entity()
            holder.name = "Floating_\(key)"
            world.root.addChild(holder)
            holder.position = SIMD3(centre.x, shore.water, centre.y)
            for piece in pieces { piece.setParent(holder, preservingWorldTransform: true) }
            return Floater(entity: holder, height: shore.water, radius: radius * 0.85, place: centre,
                           phase: .random(in: 0..<(2 * .pi), using: &random))
        }
    }
}

/// On the lake's water and its floating leaves: who to tell of a pinch (`DragonRideView`).
struct LakeTouchComponent: Component {
    let play: LakePlay
    /// Which leaf (`LakePlay.floaters`), nil for the water.
    let floater: Int?
}
