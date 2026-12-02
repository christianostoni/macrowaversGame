import RealityKit
import simd
import UIKit

/// What lives in the lake (from the `try/lake-island` lake, made to this lake's size): koi that now and then leap out
/// of the water in a small arc and dive back in, with rings where they leave it and fall back (a pinch on the water
/// calls one to leap near it); and scallop shells on the lake bed where the model's hidden gems were, glowing softly
/// through the water: a pinch on the water over one opens it, and its pearl rises out of the water, turning and
/// glowing, with a chime.
extension LakePlay {
    /// A koi's leap under way (`root` space, m): from where it leaves the water to where it dives back in.
    struct Fish {
        let entity: Entity
        var start = SIMD3<Float>(repeating: 0)
        var end = SIMD3<Float>(repeating: 0)
        var height: Float = 0
        var age: Float = 0
        var isLeaping = false
        var hasSplashedIn = false
    }

    /// A shell on the lake bed, its lid and its pearl, and once opened how long ago (s).
    struct Shell {
        let entity: Entity
        let lid: Entity
        let pearl: Entity
        let radius: Float
        var openedFor: Float?
        /// Where the pearl starts (`root` space).
        let pearlStart: SIMD3<Float>
    }

    /// The koi and shells were made for the other lake's model metres: this much bigger here (the model is
    /// `LakeLanding.scale` times its size; the creatures a little smaller than that, so they stay lively).
    static let creatureScale: Float = LakeLanding.scale * 0.8
    /// A leap: how long (s), how high (m above the water) and how long (m); between two (s), and how soon one
    /// follows a pinch on the water.
    static let leapDuration: Float = 1.1
    static let leapHeights: ClosedRange<Float> = (0.07 * creatureScale)...(0.14 * creatureScale)
    static let leapLengths: ClosedRange<Float> = (0.12 * creatureScale)...(0.22 * creatureScale)
    static let leapEvery: ClosedRange<Float> = 2.5...5.5
    static let leapAfterTouch: Float = 0.7
    /// The shells: how big (m, from the hinge to the rim), how deep under the water (m); a pinch this far from one
    /// (times its size) opens it; the pearl rises this high above the water (m).
    static let shellRadius: Float = 0.085 * creatureScale
    static let shellDepth: Float = 0.35
    static let shellReach: Float = 1.8
    static let pearlLift: Float = 0.8

    /// A bubble of foam (or a puff of mist) at the waterfall's foot, under its own holder at its middle, so it
    /// swells and bobs about itself.
    struct Foam {
        let holder: Entity
        let rest: SIMD3<Float>
        let phase: Float
        let speed: Float
        let isMist: Bool
    }

    /// The foam: how much it swells and shrinks (share of its size) and bobs (m); the mist swells more, slower.
    static let foamSwell: Float = 0.14
    static let foamBob: Float = 0.05
    static let mistSwell: Float = 0.22

    // MARK: - Foam

    /// The foam boils: each bubble swells and shrinks on its own beat (two rhythms mixed, never quite repeating),
    /// bobbing a little and turning slowly; the mist breathes in and out.
    func churnFoam() {
        for bubble in foam {
            let beat = time * bubble.speed + bubble.phase
            let swell = (bubble.isMist ? Self.mistSwell : Self.foamSwell) * (0.7 * sin(beat) + 0.3 * sin(2.3 * beat + 1))
            bubble.holder.scale = SIMD3(repeating: 1 + swell)
            bubble.holder.position = bubble.rest + SIMD3(0, Self.foamBob * sin(1.7 * beat + 0.5), 0)
            bubble.holder.orientation = simd_quatf(angle: 0.15 * sin(0.4 * beat), axis: SIMD3(0, 1, 0))
        }
    }

    // MARK: - Fish

    /// Starts a leap when it is time, and plays the leaps under way.
    func leapFish(deltaTime: Float) {
        if time > nextLeap, let index = fish.firstIndex(where: { !$0.isLeaping }) {
            startLeap(index, near: leapNear)
            leapNear = nil
            nextLeap = time + .random(in: Self.leapEvery)
        }
        for index in fish.indices where fish[index].isLeaping {
            var leap = fish[index]
            leap.age += deltaTime
            let progress = min(leap.age / Self.leapDuration, 1)
            let rise = leap.height * 4 * progress * (1 - progress)
            let position = leap.start + (leap.end - leap.start) * progress + SIMD3(0, rise, 0)
            // Nose along the arc: up as it leaves the water, down as it dives.
            let slope = leap.height * 4 * (1 - 2 * progress)
            let along = leap.end - leap.start
            let heading = simd_normalize(SIMD3(along.x, slope, along.z))
            leap.entity.position = position
            leap.entity.orientation = simd_quatf(from: SIMD3(0, 0, -1), to: heading)
            if progress > 0.85, !leap.hasSplashedIn {
                leap.hasSplashedIn = true
                addRipple(at: SIMD2(leap.end.x, leap.end.z), strength: Self.tapStrength * 0.8)
                if let splash { leap.entity.playAudio(splash) }
            }
            if progress >= 1 {
                leap.isLeaping = false
                leap.entity.isEnabled = false
            }
            fish[index] = leap
        }
    }

    /// A pinch on the water: a koi leaps near it soon after.
    func callFish(near place: SIMD2<Float>) {
        leapNear = place
        nextLeap = min(nextLeap, time + Self.leapAfterTouch)
    }

    private func startLeap(_ index: Int, near point: SIMD2<Float>?) {
        // Well inside the shore (near the pinch when there was one), any way.
        let room = shore.radii * 0.55
        var middle = shore.centre + SIMD2(.random(in: -1...1), .random(in: -1...1)) * room
        if let point {
            middle = point + SIMD2(.random(in: -1...1), .random(in: -1...1)) * 0.08 * Self.creatureScale
        }
        let angle = Float.random(in: 0..<(2 * .pi))
        let half = SIMD2(cos(angle), sin(angle)) * Float.random(in: Self.leapLengths) / 2
        // Both ends on the water.
        let ends = [middle - half, middle + half].map { spot in
            let relative = (spot - shore.centre) / (shore.radii * 0.8)
            return simd_length(relative) > 1 ? shore.centre + simd_normalize(relative) * shore.radii * 0.8 : spot
        }
        let depth = shore.water - 0.3
        fish[index].start = SIMD3(ends[0].x, depth, ends[0].y)
        fish[index].end = SIMD3(ends[1].x, depth, ends[1].y)
        fish[index].height = .random(in: Self.leapHeights)
        fish[index].age = 0
        fish[index].isLeaping = true
        fish[index].hasSplashedIn = false
        fish[index].entity.isEnabled = true
        addRipple(at: ends[0], strength: Self.tapStrength * 0.8)
    }

    // MARK: - Shells

    /// The shell under a pinch on the water at `place`, opened; whether there was one.
    func openShell(near place: SIMD2<Float>) -> Bool {
        let nearest = shells.indices.filter { shells[$0].openedFor == nil }.min { first, second in
            simd_distance(level(shells[first].entity), place) < simd_distance(level(shells[second].entity), place)
        }
        guard let index = nearest,
              simd_distance(level(shells[index].entity), place) < shells[index].radius * Self.shellReach else {
            return false
        }
        shells[index].openedFor = 0
        shells[index].pearl.setParent(root, preservingWorldTransform: true)
        if let chime { shells[index].entity.playAudio(chime) }
        addRipple(at: level(shells[index].entity), strength: Self.tapStrength)
        return true
    }

    /// Opened shells: the lid swings open on its hinge, the pearl rises out of the water and turns, bobbing.
    func playShells(deltaTime: Float) {
        for index in shells.indices {
            guard var opened = shells[index].openedFor else { continue }
            opened += deltaTime
            shells[index].openedFor = opened
            let shell = shells[index]
            let open = min(opened / 0.9, 1)
            shell.lid.orientation = simd_quatf(angle: -1.15 * (1 - (1 - open) * (1 - open)), axis: SIMD3(1, 0, 0))
            let rise = min(opened / 1.6, 1)
            let eased = rise * rise * (3 - 2 * rise)
            let start = shell.pearlStart
            let end = SIMD3(start.x, shore.water + Self.pearlLift, start.z)
            shell.pearl.position = start + (end - start) * eased + SIMD3(0, 0.1 * sin(opened * 2.2) * rise, 0)
            shell.pearl.orientation = simd_quatf(angle: opened * 1.2, axis: SIMD3(0, 1, 0))
        }
    }

    private func level(_ entity: Entity) -> SIMD2<Float> {
        let place = entity.position(relativeTo: root)
        return SIMD2(place.x, place.z)
    }

    // MARK: - Building

    /// The model's foam at the waterfall's foot (`Foam_*`) and its mist (`Waterfall_Mist_*`), each under a holder
    /// at its middle in `root`.
    static func makeFoam(in world: LakeWorld) -> [Foam] {
        var pieces: [(Entity, Bool)] = []
        LakeWorld.visit(world.island) { entity in
            let isFoam = entity.name.hasPrefix("Foam_"), isMist = entity.name.hasPrefix("Waterfall_Mist_")
            guard isFoam || isMist else { return }
            // The pieces themselves, not the meshes inside them.
            if let parent = entity.parent, parent.name.hasPrefix("Foam_") || parent.name.hasPrefix("Waterfall_Mist_") {
                return
            }
            pieces.append((entity, isMist))
        }
        var random = SeededRandom(seed: 31)
        return pieces.map { piece, isMist in
            let holder = Entity()
            holder.name = "Churning_\(piece.name)"
            world.root.addChild(holder)
            let middle = piece.visualBounds(relativeTo: world.root).center
            holder.position = middle
            piece.setParent(holder, preservingWorldTransform: true)
            return Foam(holder: holder, rest: middle, phase: .random(in: 0..<(2 * .pi), using: &random),
                        speed: isMist ? .random(in: 0.6...0.9, using: &random) : .random(in: 1.6...2.6, using: &random),
                        isMist: isMist)
        }
    }

    /// A few koi, hidden until they leap: orange, gold and pink, in the game's colours.
    static func makeFish(root: Entity) -> [Fish] {
        let colours: [(body: UIColor, fins: UIColor)] = [
            (UIColor(red: 1, green: 0.45, blue: 0.12, alpha: 1), UIColor(red: 1, green: 0.85, blue: 0.7, alpha: 1)),
            (UIColor(red: 1, green: 0.74, blue: 0.2, alpha: 1), UIColor(red: 1, green: 0.95, blue: 0.8, alpha: 1)),
            (UIColor(red: 0.95, green: 0.5, blue: 0.62, alpha: 1), UIColor(red: 1, green: 0.88, blue: 0.9, alpha: 1)),
        ]
        let tail = finMesh()
        return colours.enumerated().map { index, colour in
            let fish = Entity()
            fish.name = "LakeFish_\(index + 1)"
            var skin = PhysicallyBasedMaterial()
            skin.baseColor = .init(tint: colour.body)
            skin.roughness = 0.3
            skin.clearcoat = 0.8
            skin.emissiveColor = .init(color: colour.body)
            skin.emissiveIntensity = 0.25
            var fin = PhysicallyBasedMaterial()
            fin.baseColor = .init(tint: colour.fins)
            fin.roughness = 0.4
            fin.faceCulling = .none
            fin.blending = .transparent(opacity: 0.85)
            // A slim body along −Z (the way it swims), a tail fin behind, a fin on its back.
            let shape = Entity()
            shape.scale = SIMD3(repeating: creatureScale)
            let body = ModelEntity(mesh: .generateSphere(radius: 0.5), materials: [skin])
            body.scale = SIMD3(0.024, 0.026, 0.07)
            shape.addChild(body)
            let tailFin = ModelEntity(mesh: tail, materials: [fin])
            tailFin.position = SIMD3(0, 0, 0.03)
            tailFin.scale = SIMD3(repeating: 0.035)
            shape.addChild(tailFin)
            let backFin = ModelEntity(mesh: tail, materials: [fin])
            backFin.position = SIMD3(0, 0.011, -0.004)
            backFin.orientation = simd_quatf(angle: .pi / 2, axis: SIMD3(0, 0, 1))
            backFin.scale = SIMD3(0.02, 0.016, 0.016)
            shape.addChild(backFin)
            fish.addChild(shape)
            fish.isEnabled = false
            root.addChild(fish)
            return Fish(entity: fish)
        }
    }

    /// Shells where the model's hidden gems were (the gems hidden), each with a pearl inside, just under the water,
    /// glowing softly so they show through it.
    static func makeShells(in world: LakeWorld, water: Float) -> [Shell] {
        var outside = PhysicallyBasedMaterial()
        outside.baseColor = .init(tint: UIColor(red: 0.96, green: 0.78, blue: 0.76, alpha: 1))
        outside.roughness = 0.45
        outside.emissiveColor = .init(color: UIColor(red: 0.98, green: 0.72, blue: 0.68, alpha: 1))
        outside.emissiveIntensity = 0.45
        outside.faceCulling = .none
        var inside = PhysicallyBasedMaterial()
        inside.baseColor = .init(tint: UIColor(red: 1, green: 0.93, blue: 0.9, alpha: 1))
        inside.roughness = 0.2
        inside.clearcoat = 1.0
        inside.emissiveColor = .init(color: UIColor(red: 1, green: 0.9, blue: 0.86, alpha: 1))
        inside.emissiveIntensity = 0.35
        inside.faceCulling = .none
        var nacre = PhysicallyBasedMaterial()
        nacre.baseColor = .init(tint: UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1))
        nacre.roughness = 0.08
        nacre.clearcoat = 1.0
        nacre.emissiveColor = .init(color: UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1))
        nacre.emissiveIntensity = 0.6

        let radius = shellRadius
        let bottom = shellMesh(radius: radius, height: -0.016 * creatureScale)
        let top = shellMesh(radius: radius, height: 0.022 * creatureScale)
        var shells: [Shell] = []
        for index in 1...3 {
            guard let gem = world.island.findEntity(named: "HiddenGem_\(index)") else { continue }
            let spot = gem.position(relativeTo: world.root)
            gem.isEnabled = false
            let shell = Entity()
            shell.name = "Shell_\(index)"
            world.root.addChild(shell)
            shell.position = SIMD3(spot.x, water - shellDepth, spot.z)
            shell.orientation = simd_quatf(angle: Float(index) * 2.1, axis: SIMD3(0, 1, 0))
            shell.addChild(ModelEntity(mesh: bottom, materials: [outside, inside]))
            // The lid turns on the hinge at the shell's back (its origin).
            let lid = ModelEntity(mesh: top, materials: [outside, inside])
            shell.addChild(lid)
            let pearl = ModelEntity(mesh: .generateSphere(radius: 0.022 * creatureScale), materials: [nacre])
            pearl.name = "ShellPearl_\(index)"
            pearl.position = SIMD3(0, 0.01 * creatureScale, -radius * 0.55)
            shell.addChild(pearl)
            shells.append(Shell(entity: shell, lid: lid, pearl: pearl, radius: radius,
                                pearlStart: pearl.position(relativeTo: world.root)))
        }
        return shells
    }

    /// A fan-shaped fin in the YZ plane, from its root (the origin) backwards (+Z), one unit long.
    private static func finMesh() -> MeshResource {
        let positions: [SIMD3<Float>] = [
            SIMD3(0, 0, 0), SIMD3(0, 0.55, 0.9), SIMD3(0, 0.15, 0.7), SIMD3(0, 0, 0.8), SIMD3(0, -0.15, 0.7),
            SIMD3(0, -0.55, 0.9),
        ]
        var descriptor = MeshDescriptor(name: "Fin")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals([SIMD3<Float>](repeating: SIMD3(1, 0, 0), count: positions.count))
        descriptor.primitives = .triangles([0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])
        return (try? MeshResource.generate(from: [descriptor])) ?? .generatePlane(width: 0.01, depth: 0.01)
    }

    /// A scallop shell's half: a fan of ribs from the hinge (its origin) towards −Z, domed by `height` (negative for
    /// the lower half). Faces outside take the first material, inside the second.
    private static func shellMesh(radius: Float, height: Float) -> MeshResource {
        let fans = 24
        let steps = 8
        let spread: Float = 1.25
        var positions: [SIMD3<Float>] = []
        for fan in 0...fans {
            let angle = -spread + 2 * spread * Float(fan) / Float(fans)
            let rib = 0.18 * abs(sin(Float(fan) * .pi / 2))
            for step in 0...steps {
                let along = Float(step) / Float(steps)
                let reach = radius * along * (0.25 + 0.75 * along).squareRoot()
                let dome = height * (sin(along * .pi) * (1 - 0.35 * along) + rib * along)
                positions.append(SIMD3(sin(angle) * reach, dome * cos(angle * 0.6), -cos(angle) * reach))
            }
        }
        var outer: [UInt32] = []
        var inner: [UInt32] = []
        let column = UInt32(steps + 1)
        for fan in 0..<UInt32(fans) {
            for step in 0..<UInt32(steps) {
                let corner = fan * column + step
                let quad = [corner, corner + column, corner + column + 1, corner + 1]
                let faces = [quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]]
                let flipped = [quad[0], quad[2], quad[1], quad[0], quad[3], quad[2]]
                outer += height > 0 ? flipped : faces
                inner += height > 0 ? faces : flipped
            }
        }
        // Smooth normals from the outer faces, so the ribs catch the light.
        var normals = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for face in stride(from: 0, to: outer.count, by: 3) {
            let (first, second, third) = (Int(outer[face]), Int(outer[face + 1]), Int(outer[face + 2]))
            let normal = simd_cross(positions[second] - positions[first], positions[third] - positions[first])
            for vertex in [first, second, third] { normals[vertex] += normal }
        }
        normals = normals.map { simd_length($0) > 1e-8 ? simd_normalize($0) : SIMD3(0, height > 0 ? 1 : -1, 0) }
        var descriptor = MeshDescriptor(name: "Shell")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(outer + inner)
        descriptor.materials = .perFace([UInt32](repeating: 0, count: outer.count / 3)
            + [UInt32](repeating: 1, count: inner.count / 3))
        return (try? MeshResource.generate(from: [descriptor])) ?? .generateSphere(radius: radius)
    }
}
