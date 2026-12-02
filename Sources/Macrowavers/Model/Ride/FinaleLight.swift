import Foundation

/// The light at the medallion's heart filling the player's view at the end of the finale (`ShamsehFinale`): how
/// opaque it is through the dragon's flight into the medallion. Usually it fills the view in ~1.4 s, at full
/// brightness; with Dim Flashing Lights (the player's accessibility setting) it comes up over ~4 s and stays soft.
enum FinaleLight {
    /// How far into the flight (0…1) the light starts, and how opaque it ends: usually, and dimmed.
    static let usualStart: Float = 0.8
    static let dimmedStart: Float = 0.4
    static let dimmedOpacity: Float = 0.6

    /// Its opacity `flight` (0…1) into the flight.
    static func opacity(flight: Float, dimsFlashingLights: Bool) -> Float {
        dimsFlashingLights
            ? dimmedOpacity * Elixir.smoothstep(from: dimmedStart, to: 1, flight)
            : Elixir.smoothstep(from: usualStart, to: 1, flight)
    }
}
