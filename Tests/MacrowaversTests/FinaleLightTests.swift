import Testing
@testable import Macrowavers

/// The finale's light filling the view (`FinaleLight`): with Dim Flashing Lights it comes up slowly and stays soft.
struct FinaleLightTests {
    private let flightTime = DragonRideSystem.finaleFlight

    /// Seconds the light takes from first showing to its fullest.
    private func riseTime(dims: Bool) -> Float {
        let steps = (0...1000).map { Float($0) / 1000 }
        let first = steps.first { FinaleLight.opacity(flight: $0, dimsFlashingLights: dims) > 0.01 } ?? 1
        let full = FinaleLight.opacity(flight: 1, dimsFlashingLights: dims)
        let last = steps.first { FinaleLight.opacity(flight: $0, dimsFlashingLights: dims) >= full - 0.01 } ?? 1
        return (last - first) * flightTime
    }

    @Test func theUsualLightFillsTheViewQuickly() {
        #expect(FinaleLight.opacity(flight: 0.5, dimsFlashingLights: false) == 0)
        #expect(FinaleLight.opacity(flight: 1, dimsFlashingLights: false) == 1)
        #expect(riseTime(dims: false) < 2)
    }

    @Test func dimmedItComesUpSlowlyAndStaysSoft() {
        #expect(FinaleLight.opacity(flight: 1, dimsFlashingLights: true) <= FinaleLight.dimmedOpacity)
        #expect(FinaleLight.dimmedOpacity < 1)
        #expect(riseTime(dims: true) >= 3.5)
    }

    @Test func theLightNeverDimsAsTheFlightGoesOn() {
        for dims in [false, true] {
            let values = (0...100).map { FinaleLight.opacity(flight: Float($0) / 100, dimsFlashingLights: dims) }
            #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
        }
    }
}
