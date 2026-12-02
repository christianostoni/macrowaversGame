import Foundation
import simd

/// The island dragon's sounds (`DragonEffects` plays them from its head), each with its caption for players who
/// cannot hear it (`SoundCaptionView`).
enum DragonSound: String, CaseIterable {
    /// About to lose its temper (`DragonMood.restless`): the warning before a fit.
    case growl = "DragonGrowl"
    /// Rears up and roars at the player.
    case roar = "DragonRoar"
    /// Turns around in its fit.
    case rumble = "DragonRumble"
    /// Lashes its tail, coils up, or flies at the player.
    case whoosh = "DragonWhoosh"

    /// What the sound says, in the player's language.
    var caption: LocalizedStringResource {
        switch self {
        case .growl: "[the dragon growls]"
        case .roar: "[the dragon roars]"
        case .rumble: "[the dragon thrashes]"
        case .whoosh: "[the dragon swoops]"
        }
    }
}

/// Which sounds a change of the dragon makes: a new move of its fit, flying to the player, or growing restless. One
/// rule for the speaker (`DragonEffects`) and the captions (`DragonBodySystem`), each with its own cue.
struct DragonSoundCue {
    private var lastAction: DragonAction?
    private var lastManeuver: DragonFlight.Maneuver?
    private var lastMood: DragonMood?

    /// The sounds this frame starts (none while nothing changes).
    mutating func sounds(mood: DragonMood, action: DragonAction?, maneuver: DragonFlight.Maneuver?) -> [DragonSound] {
        var sounds: [DragonSound] = []
        if action != lastAction {
            lastAction = action
            if let sound = Self.sound(for: action) { sounds.append(sound) }
        }
        if maneuver != lastManeuver {
            lastManeuver = maneuver
            if maneuver == .approach { sounds.append(.whoosh) }
        }
        if mood != lastMood {
            if mood == .restless { sounds.append(.growl) }
            lastMood = mood
        }
        return sounds
    }

    private static func sound(for action: DragonAction?) -> DragonSound? {
        switch action {
        case .rearUp: .roar
        case .turn: .rumble
        case .tailLash, .coil: .whoosh
        case nil: nil
        }
    }
}

/// Where a sound came from when the player was not looking that way: the caption points there.
enum CaptionDirection: Equatable {
    case left, right, behind

    /// Within this angle of the gaze, sideways, the dragon is in view: no arrow.
    static let inView: Float = 40 * .pi / 180

    /// Where `source` is for eyes at `eyes` looking along `forward` (heights ignored: up or down, ahead is in view).
    static func of(source: SIMD3<Float>, eyes: SIMD3<Float>, forward: SIMD3<Float>) -> CaptionDirection? {
        let toSource = SIMD2(source.x - eyes.x, source.z - eyes.z)
        let ahead = SIMD2(forward.x, forward.z)
        guard simd_length(toSource) > 1e-4, simd_length(ahead) > 1e-4 else { return nil }
        let to = simd_normalize(toSource)
        let look = simd_normalize(ahead)
        let angle = acos(min(max(simd_dot(to, look), -1), 1))
        if angle <= inView { return nil }
        if angle > .pi * 0.75 { return .behind }
        // Looking along -z, +x is to the right: the sign of the 2D cross product tells the side.
        return look.x * to.y - look.y * to.x > 0 ? .right : .left
    }
}

/// A sound's caption on screen: which sound, where it came from, and a number of its own so a caption going away
/// never takes a newer one with it.
struct SoundCaption: Equatable {
    let sound: DragonSound
    let direction: CaptionDirection?
    let id: Int
}
