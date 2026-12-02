import RealityKit
import simd

/// Where the dragon lands in the lake world: on open grass in front of the lake, facing the waterfall across the
/// water, its head short of the shore and its body and tail on the meadow behind. The player steps off to its left.
/// Stones and plants of the model that would be under the dragon or where the player stands are moved aside, so
/// neither lands inside a rock.
extension LakeWorld {
    /// The landing (`island` space, the model's units).
    struct Spots {
        /// Where the player's seat comes to rest (on the grass), where they stand once off, and the point the dragon
        /// faces: straight ahead over the lake, the way the player then faces its middle.
        let landing: SIMD3<Float>
        let stand: SIMD3<Float>
        let lakeCentre: SIMD3<Float>
        /// From the lake towards the landing spot (level, unit): the dragon comes down from that side.
        let approach: SIMD2<Float>
    }

    /// The dragon's room (m): its head and snout ahead of the seat, its body and tail behind, and how wide it
    /// lies; the player's room, how far to the side of the dragon they stand, and how far from the bank (in the
    /// middle in front of the lake).
    static let headRoom: Float = 2.6
    static let tailRoom: Float = 5.2
    static let dragonWidth: Float = 2.6
    static let standRoom: Float = 1.4
    static let standAside: Float = 3
    static let standFromBank: Float = 3.5
    /// The model's pieces moved aside when in the way, by the start of their name (the hill's rocks stay).
    static let movable = ["Island_Stone", "ShoreStone", "LandingRock", "Island_Bush", "Island_Flower", "Fern",
                          "Reed", "Mushroom", "Hill_Small"]

    /// Where to stand: in the middle in front of the lake, on the side away from the waterfall's hill (the lake and
    /// the waterfall straight ahead), `standFromBank` from its bank; the dragon lands beside, to the player's right,
    /// its head `headRoom` short of the bank, and they step off its back to its left. nil without the lake or the
    /// hill in the model.
    @MainActor
    static func findSpots(in model: Entity, island: Entity, meadow: Float) -> Spots? {
        guard let water = model.findEntity(named: "Lake_Water"),
              let hill = model.findEntity(named: "Waterfall") ?? model.findEntity(named: "Hill_Back") else {
            return nil
        }
        let scale = LakeLanding.scale
        let lake = water.visualBounds(relativeTo: island)
        let bank = (model.findEntity(named: "Lake_Bank") ?? water).visualBounds(relativeTo: island)
        let centre = lake.center
        let away = SIMD2(centre.x - hill.visualBounds(relativeTo: island).center.x,
                         centre.z - hill.visualBounds(relativeTo: island).center.z)
        guard simd_length(away) > 0.0001 else { return nil }
        let approach = simd_normalize(away)
        // How far the bank reaches from the lake's middle that way (an ellipse in its box).
        let half = SIMD2(bank.extents.x, bank.extents.z) / 2
        let reach = 1 / simd_length(approach / half)
        let middle = SIMD2(centre.x, centre.z)
        // The player's left, facing the lake.
        let left = SIMD2(-approach.y, approach.x)
        let standPlace = middle + approach * (reach + standFromBank / scale)
        let beside = -left * (standAside / scale)
        let place = middle + beside + approach * (reach + headRoom / scale)
        func onGrass(_ place: SIMD2<Float>) -> SIMD3<Float> {
            SIMD3(place.x, meadow, place.y)
        }
        // The dragon faces straight over the lake, parallel to the player's view of its middle.
        let ahead = middle + beside
        return Spots(landing: onGrass(place), stand: onGrass(standPlace),
                     lakeCentre: SIMD3(ahead.x, centre.y, ahead.y), approach: approach)
    }

    /// Moves the model's stones and plants out of the dragon's room and the player's, sideways, just clear.
    @MainActor
    static func clear(_ spots: Spots, in model: Entity, island: Entity) {
        let scale = LakeLanding.scale
        let landing = SIMD2(spots.landing.x, spots.landing.z)
        // The dragon along its length: from its head (towards the lake) to its tail.
        let head = landing - spots.approach * (headRoom / scale)
        let tail = landing + spots.approach * (tailRoom / scale)
        let stand = SIMD2(spots.stand.x, spots.stand.z)
        var pieces: [Entity] = []
        visit(model) { entity in
            guard movable.contains(where: entity.name.hasPrefix),
                  entity.parent.map({ !movable.contains(where: $0.name.hasPrefix) }) ?? true else { return }
            pieces.append(entity)
        }
        for piece in pieces {
            let bounds = piece.visualBounds(relativeTo: island)
            let middle = SIMD2(bounds.center.x, bounds.center.z)
            let size = max(bounds.extents.x, bounds.extents.z) / 2
            var push = SIMD2<Float>.zero
            for (from, to, room) in [(head, tail, dragonWidth / 2 / scale), (stand, stand, standRoom / scale)] {
                let nearest = closest(on: from, to, to: middle - push)
                let offset = middle - push - nearest
                let distance = simd_length(offset)
                let needed = room + size + 0.3 / scale
                guard distance < needed else { continue }
                let side = distance > 0.0001 ? offset / distance : SIMD2(-spots.approach.y, spots.approach.x)
                push -= side * (needed - distance)
            }
            guard push != .zero else { continue }
            let position = piece.position(relativeTo: island)
            piece.setPosition(position - SIMD3(push.x, 0, push.y), relativeTo: island)
        }
    }

    /// The point of the segment from `start` to `end` closest to `point`.
    private static func closest(on start: SIMD2<Float>, _ end: SIMD2<Float>, to point: SIMD2<Float>) -> SIMD2<Float> {
        let segment = end - start
        let length = simd_length_squared(segment)
        guard length > 0 else { return start }
        let along = min(max(simd_dot(point - start, segment) / length, 0), 1)
        return start + segment * along
    }
}
