import RealityKit
import simd
import UIKit

/// The world the dragon lands in after the ride: not an island floating in the sky but the ground itself. The lake
/// model (`LakeIsland.usdz`: the lake, the purple rock hill with its waterfall and cave, the plants) stands in the
/// middle of a wide valley of low-poly grass that rolls away into hills and mountains on the horizon, under the
/// ride's night sky. The model's floating-island body (rock underside, roots, floating pieces) is taken away, its
/// stones and plants are scattered over the valley, and everything but the water is painted with the sky's own
/// airbrush shader (`RideAirbrush`), each piece in its own colour, so the ground and the sky read as one world.
struct LakeWorld {
    /// The whole world (metres, unscaled): placed and turned under the landing (`LakeLanding`).
    let root: Entity
    /// The lake model, `LakeLanding.scale` times its size, centred on `root`.
    let island: Entity
    /// Where the dragon lands and the player steps off, cleared of stones and plants (`LakeLandingSpot.swift`);
    /// nil without the airbrush (the model's own markers then).
    let spots: Spots?
    /// The lake's outline, which the ground follows; nil without the airbrush or the water in the model.
    let shore: Shore?

    /// The valley's ground, around the lake model's middle (m): a meadow a little above the water, dipping into a
    /// basin under the lake, rolling beyond, rising into a bowl of hills towards the horizon, then mountains. Rings
    /// a metre apart around the lake, so the shore follows it; wider apart further out.
    static let meadowRadius: Float = 24
    static let groundRadius: Float = 330
    static let ringRadii: [Float] = Array(stride(from: Float(0), through: 32, by: 1))
        + [36, 42, 54, 68, 84, 102, 124, 150, 180, 215, 255, 295, 330]
    static let groundSegments = 96
    static let bowlStart: Float = 120
    static let bowlHeight: Float = 85
    /// The meadow this far above the lake's water (m); under the water, the basin this deep below it.
    static let shoreHeight: Float = 0.12
    static let basinDepth: Float = 2
    /// The ground's dip under the lake, in the lake's box's size (1: its edge, an ellipse): the basin's floor inside
    /// `dip.lowerBound`, rising to the meadow at `dip.upperBound` (the model's bank covers the water's edge).
    static let dip: ClosedRange<Float> = 0.85...1.05
    /// Where the leaves keep off the shore and the player stands from: this far into the water's own edge (1).
    static let shoreline: Float = 0.94

    /// The lake's water (m, `root` space): its middle (level), how far its water reaches from there every way
    /// (`edges.count` directions around, from +x towards +z), and its height; its box's half-widths (level).
    struct Shore {
        let centre: SIMD2<Float>
        let edges: [Float]
        let water: Float
        let radii: SIMD2<Float>

        /// How far the water reaches from the middle towards `place` (m).
        func edge(towards place: SIMD2<Float>) -> Float {
            let offset = place - centre
            let turns = (atan2(offset.y, offset.x) / (2 * .pi) + 1) * Float(edges.count)
            let lower = Int(turns.rounded(.down))
            let fraction = turns - Float(lower)
            let (near, far) = (edges[lower % edges.count], edges[(lower + 1) % edges.count])
            return near + (far - near) * fraction
        }

        /// How far out `place` is, in the lake's own size that way (1: where its water ends).
        func across(_ place: SIMD2<Float>) -> Float {
            simd_length(place - centre) / max(edge(towards: place), 0.01)
        }

        /// Where the grass meets the water, from the middle towards `place` (m).
        func waterline(towards place: SIMD2<Float>) -> Float {
            edge(towards: place) * LakeWorld.shoreline
        }
    }
    /// Directions around the lake its outline is measured in.
    static let shoreDirections = 90
    /// The mountains on the horizon: how many, how far (m), how tall (m).
    static let mountainCount = 14
    static let mountainDistance: ClosedRange<Float> = 250...320
    static let mountainHeight: ClosedRange<Float> = 70...150
    /// The model's stones and plants, scattered over the valley: how many, from and to how far (m).
    static let scatterCount = 90
    static let scatterDistance: ClosedRange<Float> = 22...130
    /// No scattered piece within this angle (rad) of the dragon's way down, seen from the lake.
    static let approachClearing: Float = 0.5

    /// The valley's grass (linear sRGB): the island's grass colours, darker on the faces turned to the player,
    /// lighter to their rims.
    static let groundRamp: RideAirbrush.Ramp = [
        (SIMD3(0.01, 0.16, 0.12), 0), (RidePalette.teal, 0.4), (SIMD3(0.18, 0.68, 0.56), 0.72), (RidePalette.mint, 1),
    ]
    static let mountainRamp: RideAirbrush.Ramp = [
        (SIMD3(0.02, 0.03, 0.08), 0), (RidePalette.slate, 0.35), (RidePalette.violet * 0.8, 0.7), (RidePalette.lilac, 1),
    ]

    /// Pieces of the model kept as they are (water, light, the cave's dark), by the start of their name.
    static let keptAsTheyAre = ["Lake_Water", "Lake_Bed", "Lake_Ripple", "Waterfall",
                                "Pearl", "HiddenGem", "Cave_Dark"]
    /// The floating island's body, taken away: the world has ground instead. And the lake's bank and the foam
    /// line along its shore: the water reaches under the grass (`waterReach`), so they lay on the water as a line.
    static let islandBody = ["Island_RockBody", "Island_Root", "Island_Floater", "Island_Debris", "Icosphere",
                             "Island_GrassTop", "Lake_Bank", "Lake_ShoreFoam"]
    /// The model's pieces scattered over the valley, by the start of their name.
    static let scattered = ["Island_Stone", "ShoreStone", "Fern", "Reed", "Island_Flower", "Island_Bush"]

    /// Builds the world around `model` (the lake model, loaded); `airbrush` paints it (nil: the model's own
    /// materials, made to glow a little in the night, and no valley around it).
    @MainActor
    init(model: Entity, airbrush: RideAirbrush?) {
        let root = Entity()
        root.name = "LakeWorld"
        let island = Entity()
        island.name = "LakeIslandHolder"
        island.addChild(model)
        island.scale = SIMD3(repeating: LakeLanding.scale)
        root.addChild(island)
        self.root = root
        self.island = island

        guard let airbrush else {
            Self.lightUp(model)
            spots = nil
            shore = nil
            return
        }
        let scale = LakeLanding.scale
        let shore = Self.shore(in: model, island: island)
        self.shore = shore
        // The meadow: just above the water; without the lake, under the model's own grass.
        let meadow = shore.map { ($0.water + Self.shoreHeight) / scale } ?? Self.meadowHeight(Self.grassPoints(in: island))
        // Measured on the model as it came (by its lake's bank, taken away next).
        let spots = Self.findSpots(in: model, island: island, meadow: meadow)
        self.spots = spots
        Self.removeIslandBody(from: model)
        var painter = Painter(airbrush: airbrush)
        painter.paint(model)
        var random = SeededRandom(seed: 1_402)
        let grass = Self.groundHeight(meadow: meadow * scale, shore: shore)
        root.addChild(Self.makeGround(height: grass, airbrush: airbrush))
        root.addChild(Self.makeMountains(height: grass, airbrush: airbrush, using: &random))
        Self.widenWater(in: model)
        scatter(from: model, height: grass, keepingClear: spots?.approach, using: &random)
        if let spots { Self.clear(spots, in: model, island: island) }
    }

    // MARK: - The ground

    /// The water reaches this much further out than in the model (its edge alone), so its edge lies under the
    /// grass rising out of the lake's dip: the grass meets the water, no strip of the dip between them.
    static let waterReach: Float = 1.12

    /// Widens the lake's water about its middle, level (once the ground is shaped by its own size).
    @MainActor
    static func widenWater(in model: Entity) {
        guard let water = model.findEntity(named: "Lake_Water"), let parent = water.parent else { return }
        // The model's pieces stand Z-up in their parent.
        let middle = water.visualBounds(relativeTo: parent).center
        let stretch = SIMD3<Float>(waterReach, waterReach, 1)
        water.scale *= stretch
        water.position += (SIMD3(middle.x, middle.y, water.position.z) - water.position)
            * (SIMD3(repeating: 1) - stretch)
    }

    /// The lake's water in `root` space (m), its outline measured from its mesh: nil without its water in the model.
    @MainActor
    static func shore(in model: Entity, island: Entity) -> Shore? {
        guard let water = model.findEntity(named: "Lake_Water") else { return nil }
        let scale = LakeLanding.scale
        let bounds = water.visualBounds(relativeTo: island)
        let centre = SIMD2(bounds.center.x, bounds.center.z) * scale
        let count = shoreDirections
        var edges = [Float](repeating: 0, count: count)
        visit(water) { entity in
            guard let mesh = entity.components[ModelComponent.self]?.mesh else { return }
            let transform = entity.transformMatrix(relativeTo: island)
            // Each instance of the mesh's models in its own place (the model's meshes are turned Z-up in them).
            let models = Dictionary(mesh.contents.models.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for instance in mesh.contents.instances {
                guard let model = models[instance.model] else { continue }
                let placed = transform * instance.transform
                for position in model.parts.flatMap({ $0.positions.elements }) {
                    let point = placed * SIMD4(position, 1)
                    let offset = SIMD2(point.x, point.z) * scale - centre
                    let turns = (atan2(offset.y, offset.x) / (2 * .pi) + 1) * Float(count)
                    let index = Int(turns.rounded(.toNearestOrEven)) % count
                    edges[index] = max(edges[index], simd_length(offset))
                }
            }
        }
        // Directions no point fell in: between their neighbours.
        guard edges.contains(where: { $0 > 0 }) else { return nil }
        while edges.contains(0) {
            edges = edges.indices.map { index in
                guard edges[index] == 0 else { return edges[index] }
                let neighbours = [edges[(index + count - 1) % count], edges[(index + 1) % count]].filter { $0 > 0 }
                return neighbours.isEmpty ? 0 : neighbours.reduce(0, +) / Float(neighbours.count)
            }
        }
        // The water's box reaches its edge's furthest wobble.
        let half = SIMD2(bounds.extents.x, bounds.extents.z) / 2 * scale
        // An outline out of its box (a mesh read wrong): the ellipse in the box instead.
        if edges.contains(where: { $0 > simd_length(half) * 1.02 || $0 < min(half.x, half.y) * 0.3 }) {
            print("⚠️ the lake's outline came out of its box: its ellipse instead")
            edges = (0..<count).map { index in
                let angle = 2 * Float.pi * Float(index) / Float(count)
                return 1 / simd_length(SIMD2(cos(angle), sin(angle)) / half)
            }
        }
        return Shore(centre: centre, edges: edges, water: bounds.center.y * scale, radii: half / 1.05)
    }

    /// The ground's height (m, `root` space) at a place in the valley: `meadow` around the lake model, down into a
    /// basin under the lake.
    static func groundHeight(meadow: Float, shore: Shore?) -> (SIMD2<Float>) -> Float {
        { place in
            var dip: Float = 0
            if let shore {
                let across = simd_length((place - shore.centre) / shore.radii)
                let floor = shore.water - basinDepth
                dip = (1 - smoothstep(Self.dip.lowerBound, Self.dip.upperBound, across)) * (meadow - floor)
            }
            let radius = simd_length(place)
            let angle = atan2(place.y, place.x)
            let rolling = smoothstep(meadowRadius, meadowRadius + 18, radius) * (1 + radius / 60)
                * (0.9 * sin(angle * 5 + radius * 0.05) * sin(radius * 0.09) + 0.5 * sin(angle * 9 - radius * 0.13))
            let bowl = radius > bowlStart
                ? pow((radius - bowlStart) / (groundRadius - bowlStart), 2) * bowlHeight * (0.7 + 0.3 * sin(3 * angle + 1))
                : 0
            return meadow + rolling + bowl - dip
        }
    }

    /// The valley: a low-poly disc of flat facets, rings around the middle, airbrushed like the grass.
    @MainActor
    static func makeGround(height: (SIMD2<Float>) -> Float, airbrush: RideAirbrush) -> Entity {
        var mesh = RideShapes.Mesh()
        let segments = groundSegments
        let rings: [[SIMD3<Float>]] = ringRadii.enumerated().map { ringIndex, radius in
            if radius == 0 { return [SIMD3(0, height(.zero), 0)] }
            // Every other ring turned half a step: triangles, not squares, like the island's grass.
            let shift = ringIndex.isMultiple(of: 2) ? 0 : 0.5
            return (0..<segments).map { index in
                let angle = 2 * Float.pi * (Float(index) + Float(shift)) / Float(segments)
                let place = SIMD2(radius * cos(angle), radius * sin(angle))
                return SIMD3(place.x, height(place), place.y)
            }
        }
        for (inner, outer) in zip(rings, rings.dropFirst()) {
            for index in 0..<segments {
                let next = (index + 1) % segments
                if inner.count == 1 {
                    addFacet(inner[0], outer[index], outer[next], to: &mesh)
                } else {
                    addFacet(inner[index], outer[index], outer[next], to: &mesh)
                    addFacet(inner[index], outer[next], inner[next], to: &mesh)
                }
            }
        }
        var material = airbrush.material(groundRamp, grainScale: 3)
        material.faceCulling = .back
        let ground = ModelEntity(mesh: RideScenery.resource(mesh, name: "LakeWorldGround"), materials: [material])
        ground.name = "LakeWorldGround"
        return ground
    }

    /// A flat facet facing up (its own vertices, so the low-poly faces stay sharp).
    private static func addFacet(_ first: SIMD3<Float>, _ second: SIMD3<Float>, _ third: SIMD3<Float>,
                                 to mesh: inout RideShapes.Mesh) {
        var normal = simd_cross(second - first, third - first)
        var corners = [first, second, third]
        if normal.y < 0 {
            normal = -normal
            corners = [first, third, second]
        }
        let start = UInt32(mesh.positions.count)
        mesh.positions += corners
        mesh.normals += Array(repeating: simd_normalize(normal), count: 3)
        mesh.indices += [start, start + 1, start + 2]
    }

    /// Mountains all around the horizon, standing on the valley's rim (the sky's mountains, opaque, in the
    /// rocks' purples).
    @MainActor
    static func makeMountains(height: (SIMD2<Float>) -> Float, airbrush: RideAirbrush,
                              using random: inout SeededRandom) -> Entity {
        let holder = Entity()
        holder.name = "LakeWorldMountains"
        var material = airbrush.material(mountainRamp, grainScale: 4)
        material.faceCulling = .back
        let meshes = (0..<4).map { _ in RideShapes.mountain(height: 100, using: &random) }
        let shapes = meshes.enumerated().map { index, mesh in
            RideScenery.resource(mesh, name: "LakeMountain\(index)")
        }
        // Each shape's foot: the points of its spires' bases (every 4th, enough to find the lowest ground under it).
        let feet = meshes.map { mesh in
            mesh.positions.filter { $0.y < 1 }.enumerated().compactMap { $0.offset.isMultiple(of: 4) ? $0.element : nil }
        }
        for index in 0..<mountainCount {
            let mountain = ModelEntity(mesh: shapes[index % shapes.count], materials: [material])
            let angle = 2 * Float.pi * (Float(index) + Float.random(in: -0.3...0.3, using: &random))
                / Float(mountainCount)
            let distance = Float.random(in: mountainDistance, using: &random)
            let place = SIMD2(distance * cos(angle), distance * sin(angle))
            mountain.scale = SIMD3(repeating: Float.random(in: mountainHeight, using: &random) / 100)
            mountain.orientation = simd_quatf(angle: .random(in: 0..<(2 * .pi), using: &random), axis: SIMD3(0, 1, 0))
            // Down to the lowest ground under its whole foot: the valley rises towards the horizon, and a wide
            // mountain stood at its middle's height floated off the slope on its downhill side.
            let foot = feet[index % feet.count].map { point in
                let under = mountain.orientation.act(point * mountain.scale)
                return height(place + SIMD2(under.x, under.z))
            }
            mountain.position = SIMD3(place.x, min(foot.min() ?? height(place), height(place)) - 6, place.y)
            holder.addChild(mountain)
        }
        return holder
    }
}

// MARK: - The lake model

extension LakeWorld {

    /// The meadow's grass height (model space, `island`'s units): low in the middle of the model's grass top, so
    /// the valley's ground lies just under it.
    static func meadowHeight(_ points: [SIMD3<Float>]) -> Float {
        var heights: [Float] = []
        var reach: Float = 0
        for point in points { reach = max(reach, simd_length(SIMD2(point.x, point.z))) }
        for point in points where simd_length(SIMD2(point.x, point.z)) < reach * 0.6 { heights.append(point.y) }
        guard !heights.isEmpty else { return 0 }
        heights.sort()
        return heights[heights.count / 20]
    }

    /// The model's grass top, as points (`island` space).
    @MainActor
    static func grassPoints(in island: Entity) -> [SIMD3<Float>] {
        var points: [SIMD3<Float>] = []
        visit(island) { entity in
            guard entity.name.hasPrefix("Island_GrassTop"), let model = entity.components[ModelComponent.self]
            else { return }
            let transform = entity.transformMatrix(relativeTo: island)
            for part in model.mesh.contents.models.flatMap({ Array($0.parts) }) {
                for position in part.positions.elements {
                    let point = transform * SIMD4(position, 1)
                    points.append(SIMD3(point.x, point.y, point.z))
                }
            }
        }
        return points
    }

    /// Takes away the floating island's body: the world has ground under the lake.
    @MainActor
    static func removeIslandBody(from model: Entity) {
        var body: [Entity] = []
        visit(model) { entity in
            if islandBody.contains(where: entity.name.hasPrefix) { body.append(entity) }
        }
        body.forEach { $0.removeFromParent() }
    }

    /// The model's stones and plants, cloned over the valley (they share their meshes and materials), each
    /// standing on the ground where it lands.
    @MainActor
    func scatter(from model: Entity, height: (SIMD2<Float>) -> Float, keepingClear approach: SIMD2<Float>?,
                 using random: inout SeededRandom) {
        var pieces: [Entity] = []
        Self.visit(model) { entity in
            guard Self.scattered.contains(where: entity.name.hasPrefix),
                  entity.parent.map({ !Self.scattered.contains(where: $0.name.hasPrefix) }) ?? true else { return }
            pieces.append(entity)
        }
        guard !pieces.isEmpty else { return }
        let holder = Entity()
        holder.name = "LakeWorldScattered"
        for _ in 0..<Self.scatterCount {
            let piece = pieces[Int.random(in: 0..<pieces.count, using: &random)]
            // The piece as it stands in the model, its foot (the lowest point) at the holder's origin.
            var transform = Transform(matrix: piece.transformMatrix(relativeTo: island))
            let bounds = piece.visualBounds(relativeTo: island)
            transform.translation -= SIMD3(transform.translation.x, bounds.min.y, transform.translation.z)
            let clone = piece.clone(recursive: true)
            clone.transform = transform
            let spot = Entity()
            spot.addChild(clone)
            let angle = Float.random(in: 0..<(2 * .pi), using: &random)
            let distance = Float.random(in: Self.scatterDistance, using: &random)
            let place = SIMD2(distance * cos(angle), distance * sin(angle))
            // None on the dragon's way down (from behind the landing spot, towards the lake).
            if let approach, simd_dot(simd_normalize(place), approach) > cos(Self.approachClearing) { continue }
            let size = LakeLanding.scale * Float.random(in: 0.8...2.2, using: &random)
            spot.scale = SIMD3(repeating: size)
            spot.orientation = simd_quatf(angle: .random(in: 0..<(2 * .pi), using: &random), axis: SIMD3(0, 1, 0))
            // A little sunk, so a piece on a slope never floats.
            spot.position = SIMD3(place.x, height(place) - 0.2, place.y)
            holder.addChild(spot)
        }
        root.addChild(holder)
    }

    /// Without the airbrush: each lit material glows a little with its own colour, so the model reads in the
    /// night sky.
    @MainActor
    static func lightUp(_ entity: Entity) {
        visit(entity) { entity in
            entity.components.remove(GroundingShadowComponent.self)
            guard var model = entity.components[ModelComponent.self] else { return }
            model.materials = model.materials.map { material in
                guard var lit = material as? PhysicallyBasedMaterial else { return material }
                lit.emissiveColor = .init(color: lit.baseColor.tint)
                lit.emissiveIntensity = 0.35
                return lit
            }
            entity.components.set(model)
        }
    }

    @MainActor
    static func visit(_ entity: Entity, _ body: (Entity) -> Void) {
        body(entity)
        for child in entity.children { visit(child, body) }
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let amount = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return amount * amount * (3 - 2 * amount)
    }
}

// MARK: - Painting

extension LakeWorld {
    /// Repaints the model's opaque pieces with the airbrush, each material in its own colour: darker on the faces
    /// turned to the player, lighter to the rims, like the sky's lanterns and mountains. Water, glass and light
    /// (see-through or glowing materials, `keptAsTheyAre`) keep their own.
    struct Painter {
        let airbrush: RideAirbrush
        /// Grain cells per model unit: ~15 a metre at the lake's size. The rocks stand right in front of the player:
        /// as coarse a grain as the far mountains' (~4 a metre) reads as big blotches up close.
        static let grainScale: Float = 120
        /// One airbrush material per colour (sRGB, to 1/64).
        private var materials: [SIMD3<Int>: ShaderGraphMaterial] = [:]

        init(airbrush: RideAirbrush) {
            self.airbrush = airbrush
        }

        @MainActor
        mutating func paint(_ entity: Entity) {
            var entities: [Entity] = []
            LakeWorld.visit(entity) { entities.append($0) }
            for entity in entities {
                entity.components.remove(GroundingShadowComponent.self)
                guard var model = entity.components[ModelComponent.self],
                      !LakeWorld.keptAsTheyAre.contains(where: entity.name.hasPrefix),
                      !(entity.parent.map { parent in LakeWorld.keptAsTheyAre.contains(where: parent.name.hasPrefix) }
                        ?? false) else { continue }
                model.materials = model.materials.map { airbrushed($0) ?? $0 }
                entity.components.set(model)
            }
        }

        /// The airbrush in `material`'s colour, nil for one kept as it is (see-through or glowing).
        private mutating func airbrushed(_ material: any RealityKit.Material) -> (any RealityKit.Material)? {
            guard let lit = material as? PhysicallyBasedMaterial else { return nil }
            if case .transparent = lit.blending { return nil }
            // Glowing (the pearl, the hidden gems): its emission, not only its intensity (1 by default, black).
            var glowRed: CGFloat = 0, glowGreen: CGFloat = 0, glowBlue: CGFloat = 0, glowAlpha: CGFloat = 0
            lit.emissiveColor.color.getRed(&glowRed, green: &glowGreen, blue: &glowBlue, alpha: &glowAlpha)
            if Float(max(glowRed, glowGreen, glowBlue)) * lit.emissiveIntensity > 0.5 { return nil }
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            guard lit.baseColor.tint.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
            let shown = SIMD3(Float(red), Float(green), Float(blue))
            let key = SIMD3<Int>((shown * 64).rounded(.toNearestOrEven))
            if let material = materials[key] { return material }
            let colour = SIMD3(pow(shown.x, 2.2), pow(shown.y, 2.2), pow(shown.z, 2.2))
            let white = SIMD3<Float>(repeating: 1)
            let ramp: RideAirbrush.Ramp = [(colour * 0.45, 0), (colour, 0.4),
                                           (simd_mix(colour, white, SIMD3(repeating: 0.2)), 0.72),
                                           (simd_mix(colour, white, SIMD3(repeating: 0.4)), 1)]
            var material = airbrush.material(ramp, grainScale: Self.grainScale)
            material.faceCulling = .back
            materials[key] = material
            return material
        }
    }
}
