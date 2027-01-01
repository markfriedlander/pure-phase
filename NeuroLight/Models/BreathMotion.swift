// ========== BLOCK 44: BreathMotion - START ==========
//
//  BreathMotion.swift
//  NeuroLight
//
//  Everything the breath visuals need at one moment of a session. The
//  ring's size, the ring's brightness and the glow behind it all come
//  from here, so they always agree and never jump where one stage of
//  the breath hands over to the next.
//
//  Checked by scripts/check_motion.sh.
//

import Foundation

nonisolated struct BreathMotion: Equatable {

    /// "Inhale" / "Hold" / "Exhale" / "Hold". Empty before the first tick.
    var stageName: String = ""

    /// 0–1 progress through the current stage. Restarts at every stage,
    /// so nothing visible may be driven from it directly.
    var phase: Double = 0

    /// How full the breath is: 0 = fully out, 1 = fully in. Continuous
    /// across every stage change.
    var fullness: Double = 0.5

    /// Brightness of the ring. 1 except during a hold, when it dips and
    /// returns. Always 1 where a hold begins and ends.
    var ringOpacity: Double = 1

    /// The ring at its smallest is 0.4 of full size.
    var ringScale: Double { 0.4 + 0.6 * fullness }

    /// Strength of the soft glow behind the ring.
    var glowOpacity: Double { 0.18 + 0.05 * fullness }

    // MARK: Working it out

    static func at(elapsed t: TimeInterval, pattern: BreathPattern) -> BreathMotion {
        let cycle = pattern.cycleDuration
        guard cycle > 0 else { return BreathMotion() }

        var remaining = t.truncatingRemainder(dividingBy: cycle)

        if remaining < pattern.inhale {
            let p = remaining / pattern.inhale
            return BreathMotion(stageName: "Inhale", phase: p, fullness: easeInOut(p))
        }
        remaining -= pattern.inhale

        if remaining < pattern.inhaleHold {
            return hold(progress: remaining / pattern.inhaleHold,
                        duration: pattern.inhaleHold, fullness: 1)
        }
        remaining -= pattern.inhaleHold

        if remaining < pattern.exhale {
            let p = remaining / pattern.exhale
            return BreathMotion(stageName: "Exhale", phase: p, fullness: 1 - easeInOut(p))
        }
        remaining -= pattern.exhale

        // Only rounding error can reach this line without an exhale hold.
        guard pattern.exhaleHold > 0 else {
            return BreathMotion(stageName: "Exhale", phase: 1, fullness: 0)
        }
        return hold(progress: min(1, remaining / pattern.exhaleHold),
                    duration: pattern.exhaleHold, fullness: 0)
    }

    /// A hold keeps the ring still at the size the breath left it, with
    /// a slow shimmer: about one dip every two seconds, always a whole
    /// number of dips so it starts and ends at full brightness. Holds
    /// under two seconds dip less, so a short one never looks like a blink.
    private static func hold(progress p: Double, duration: TimeInterval, fullness: Double) -> BreathMotion {
        let dips = max(1, (duration / 2).rounded())
        let depth = 0.3 * min(1, duration / 2)
        let dip = (1 - cos(2 * .pi * dips * p)) / 2
        return BreathMotion(stageName: "Hold", phase: p, fullness: fullness,
                            ringOpacity: 1 - depth * dip)
    }

    /// Gentle start and stop, so the breath feels organic.
    private static func easeInOut(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c < 0.5 ? 2 * c * c : 1 - pow(-2 * c + 2, 2) / 2
    }
}
// ========== BLOCK 44: BreathMotion - END ==========
