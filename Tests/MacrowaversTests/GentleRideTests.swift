import simd
import Testing
@testable import Macrowavers

/// Reduce Motion on the ride (`DragonRide.reducesMotion`): the sky the player sits still in never lurches: no speed
/// boost, turns and dives three quarters as strong and slower to build, the same steering otherwise.
struct GentleRideTests {
    private let rest = SIMD3<Float>(0, -0.3, -0.35)

    /// Flies `seconds` with both hands moved by `move` from where they took hold (ride space).
    private func ride(gentle: Bool, move: SIMD3<Float>, seconds: Float) -> DragonRide {
        var ride = DragonRide()
        ride.reducesMotion = gentle
        let still = (left: rest + SIMD3(-0.2, 0, 0), right: rest + SIMD3(0.2, 0, 0))
        let frames = [(Int((DragonRide.Settings.arrivalDuration + 0.1) * 60), nil as (SIMD3<Float>, SIMD3<Float>)?),
                      (6, (still.left, still.right)),
                      (Int(seconds * 60), (still.left + move, still.right + move))]
        for (count, hands) in frames {
            for _ in 0..<count {
                ride.holdHorns(left: hands?.0, right: hands?.1)
                ride.update(deltaTime: 1.0 / 60.0, left: hands?.0, right: hands?.1, isHandTrackingAvailable: true)
            }
        }
        return ride
    }

    @Test func pushingTheHornsNeverSpeedsTheSkyUp() {
        let push = SIMD3<Float>(0, 0, -0.2)
        #expect(ride(gentle: false, move: push, seconds: 6).speed > DragonRide.Settings.boostSpeed - 0.5)
        #expect(abs(ride(gentle: true, move: push, seconds: 6).speed - DragonRide.Settings.cruiseSpeed) < 0.05)
    }

    @Test func aFullTurnIsGentler() {
        let side = SIMD3<Float>(0.3, 0, 0)
        let usual = ride(gentle: false, move: side, seconds: 8).turnRate
        let gentle = ride(gentle: true, move: side, seconds: 8).turnRate
        #expect(abs(gentle / usual - DragonRide.Settings.gentleStrength) < 0.05)
    }

    @Test func aFullDiveIsShallower() {
        let down = SIMD3<Float>(0, -0.3, 0)
        let usual = ride(gentle: false, move: down, seconds: 8).pitch
        let gentle = ride(gentle: true, move: down, seconds: 8).pitch
        #expect(abs(gentle / usual - DragonRide.Settings.gentleStrength) < 0.05)
    }

    @Test func aTurnBuildsUpMoreSlowly() {
        let side = SIMD3<Float>(0.3, 0, 0)
        // How far each has come towards its own full turn after half a second.
        let usual = ride(gentle: false, move: side, seconds: 0.5).turnRate / ride(gentle: false, move: side, seconds: 8).turnRate
        let gentle = ride(gentle: true, move: side, seconds: 0.5).turnRate / ride(gentle: true, move: side, seconds: 8).turnRate
        #expect(gentle < usual * 0.8)
    }
}

/// Reduce Motion in chapter II's feast: with gentler turns the fruit must stay within reach, so the aim helps from
/// farther, the fruit never dodge, and they appear nearer the flight line.
struct GentleFeastTests {
    private let mouth = SIMD3<Float>(0, -0.5, -1.8)

    private func flying(gentle: Bool) -> DragonRide {
        var ride = DragonRide()
        ride.reducesMotion = gentle
        for _ in 0..<Int((DragonRide.Settings.arrivalDuration + 0.5) * 60) {
            ride.update(deltaTime: 1.0 / 60.0, left: nil, right: nil, isHandTrackingAvailable: true)
        }
        return ride
    }

    /// How far a good fruit put `distance` ahead of the mouth is after a tenth of a second, in the hardest sky.
    private func distanceAfterAMoment(from distance: Float, gentle: Bool) -> Float {
        var random = SeededRandom(seed: 4)
        let ride = flying(gentle: gentle)
        var feast = DragonFeast(ride: ride, using: &random)
        feast.setDifficulty(1)
        let mouthInSky = ride.skyFromRide(mouth)
        feast.place(plant: 0, at: mouthInSky + ride.forward * distance, kind: .apple, isPoisoned: false)
        _ = feast.update(deltaTime: 0.1, mouth: mouthInSky, ride: ride, using: &random)
        return simd_distance(feast.plants[0].position, mouthInSky)
    }

    @Test func theAimHelpsFromFarther() {
        let hardest = DragonFeast.Settings.levels[DragonFeast.Settings.levels.count - 1].pullRadius
        let start = hardest + 1
        #expect(distanceAfterAMoment(from: start, gentle: false) > start - 0.1)
        #expect(distanceAfterAMoment(from: start, gentle: true) < start - 0.2)
    }

    @Test func theFruitNeverDodge() {
        var random = SeededRandom(seed: 10)
        let ride = flying(gentle: true)
        var feast = DragonFeast(ride: ride, using: &random)
        feast.setDifficulty(1)
        let spot = ride.skyFromRide(SIMD3(0, 0, -20))
        feast.place(plant: 0, at: spot, kind: .apple, isPoisoned: true)
        for _ in 0..<Int(DragonFeast.Settings.swayPeriod * 60) {
            _ = feast.update(deltaTime: 1.0 / 60.0, mouth: ride.skyFromRide(mouth), ride: ride, using: &random)
        }
        #expect(feast.plants[0].position == spot)
    }

    @Test func theFruitAppearNearerTheFlightLine() {
        var random = SeededRandom(seed: 3)
        let ride = flying(gentle: true)
        let feast = DragonFeast(ride: ride, using: &random)
        #expect(DragonFeast.Settings.gentleSide < DragonFeast.Settings.side)
        for plant in feast.plants {
            #expect(abs(ride.rideFromSky(plant.position).x) <= DragonFeast.Settings.gentleSide + 0.01)
        }
    }
}
