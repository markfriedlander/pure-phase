// ========== BLOCK 43: FlashTiming - START ==========
//
//  FlashTiming.swift
//  NeuroLight
//
//  The arithmetic of flashing: how many flashes have gone by, and
//  whether the light is on. LightPacer decides whether to flash at all.
//
//  Everything is worked out from elapsed time, so dropped frames and
//  interruptions cannot make the flashing drift or speed up.
//
//  Checked by scripts/check_motion.sh.
//

import Foundation

nonisolated enum FlashTiming {

    /// PRISM's speed wanders this far either side of its set speed…
    static let wobbleDepth: Double = 0.2
    /// …and takes this many seconds to go round once.
    static let wobblePeriod: TimeInterval = 15

    /// The fastest this state ever flashes.
    static func topSpeed(of state: BrainwaveState) -> Double {
        state.driftEnabled ? state.hz * (1 + wobbleDepth) : state.hz
    }

    /// How many flashes have gone by since the session began.
    ///
    /// Most states flash at a fixed speed, so this is speed × time.
    /// PRISM's speed changes from moment to moment, so its flashes have
    /// to be added up along the way. Multiplying the current speed by
    /// the total time instead (as 1.0 and 2.0 did) makes the swings grow
    /// for as long as the session runs. This is that running total,
    /// solved exactly: the integral of hz × (1 + depth × sin(ωt)).
    static func cyclesCompleted(state: BrainwaveState, elapsed t: TimeInterval) -> Double {
        guard state.driftEnabled else { return state.hz * t }
        let omega = 2 * Double.pi / wobblePeriod
        return state.hz * (t + wobbleDepth / omega * (1 - cos(omega * t)))
    }

    /// How much of each flash is light. As near half as whole frames
    /// allow, and the same number of lit frames in every flash, so the
    /// brightness never wavers. 40 a second at 120 frames is three frames
    /// a flash: one lit, two dark.
    static func litShare(state: BrainwaveState, framesPerSecond fps: Double) -> Double {
        guard !state.driftEnabled, state.hz > 0 else { return 0.5 }
        let framesPerFlash = fps / state.hz
        return max(1, (framesPerFlash / 2 + 0.01).rounded(.down)) / framesPerFlash
    }

    static func isLit(state: BrainwaveState, elapsed t: TimeInterval, litShare: Double) -> Bool {
        let cycles = cyclesCompleted(state: state, elapsed: t)
        return cycles - cycles.rounded(.down) < litShare
    }
}
// ========== BLOCK 43: FlashTiming - END ==========
