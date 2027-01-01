// ========== BLOCK 47: LightPacer - START ==========
//
//  LightPacer.swift
//  NeuroLight
//
//  Makes sure the light does what the app says it does.
//
//  A screen can only change once per frame, so it needs at least two
//  frames for every flash: one lit, one dark. Ask a 60-frame screen for
//  40 flashes a second and it shows 20, with nothing to say so. So:
//
//    1. Every session starts with a steady light while the screen's
//       real speed is measured.
//    2. The light flashes only if the screen can show the set speed.
//    3. If the screen slows down later (to save power, say), the light
//       goes steady and stays steady until the session ends.
//    4. With Apple's Dim Flashing Lights setting on, it never flashes.
//
//  `doing` says which of these is happening, for the session screen.
//  Checked by scripts/check_motion.sh.
//

import Foundation

nonisolated struct LightPacer {

    enum Doing: Equatable {
        case measuring
        case flashing
        /// The screen has never been fast enough for this speed.
        case steadyScreenTooSlow
        /// It was fast enough, then slowed down.
        case steadyScreenSlowed
        /// The person has Dim Flashing Lights on.
        case steadyByRequest
    }

    private(set) var doing: Doing = .measuring

    private let state: BrainwaveState
    /// The longest a frame may last if every flash is to be shown.
    private let longestFrame: TimeInterval

    private var startedMeasuring: TimeInterval?
    private var lastFrame: TimeInterval?
    private var recentFrames: [TimeInterval] = []
    private var litShare: Double = 0.5
    private var offset: TimeInterval = 0
    private var pace: Double = 1

    init(state: BrainwaveState) {
        self.state = state
        longestFrame = 1 / (2 * max(FlashTiming.topSpeed(of: state), 0.001))
    }

    /// Call once per frame with the moment that frame will be shown.
    /// Returns true if the light is on for it.
    mutating func isLit(at t: TimeInterval) -> Bool {
        if let last = lastFrame, t > last {
            recentFrames.append(t - last)
            if recentFrames.count > 60 { recentFrames.removeFirst() }
        }
        lastFrame = t

        switch doing {
        case .measuring: measure(at: t)
        case .flashing: if hasSlowed { doing = .steadyScreenSlowed }
        case .steadyScreenTooSlow, .steadyScreenSlowed, .steadyByRequest: break
        }
        guard doing == .flashing else { return true }
        return FlashTiming.isLit(state: state, elapsed: t * pace + offset, litShare: litShare)
    }

    /// Steady from now until the session ends, even if the setting is
    /// turned off again: flashing should never start unannounced.
    mutating func dimFlashingLights() { doing = .steadyByRequest }

    /// The gap while a session was interrupted is not a slow frame.
    mutating func skipGap() { lastFrame = nil }
}
// ========== BLOCK 47: LightPacer - END ==========

// ========== BLOCK 48: LightPacer (measuring the screen) - START ==========
nonisolated private extension LightPacer {

    /// One second is enough to say yes. A fast screen may take a moment
    /// to speed up, so it gets two before the answer is no.
    mutating func measure(at t: TimeInterval) {
        let started = startedMeasuring ?? t
        startedMeasuring = started
        guard t - started >= 1, recentFrames.count >= 10 else { return }

        let frame = recentFrames.suffix(30).sorted()[min(30, recentFrames.count) / 2]
        // A "60" screen may really run at 59.94. Allow half a per cent,
        // no more: 30.5 flashes a second must not pass on 60 frames. At
        // the very limit, match the screen exactly (29.97 for 30).
        if frame <= longestFrame * 1.005 {
            pace = min(1, longestFrame / frame)
            litShare = FlashTiming.litShare(state: state, framesPerSecond: 1 / frame)
            offset = centeringOffset(at: t * pace, frame: frame)
            doing = .flashing
            recentFrames = []
        } else if t - started >= 2 {
            doing = .steadyScreenTooSlow
        }
    }

    /// Three slow frames running, or ten of the last sixty, means the
    /// screen has slowed down. A single late frame does not. Screens
    /// slow in big steps, so 10% over the limit is a safe line to draw.
    var hasSlowed: Bool {
        let slow = longestFrame * 1.1
        if recentFrames.count >= 3, recentFrames.suffix(3).allSatisfy({ $0 > slow }) { return true }
        return recentFrames.filter { $0 > slow }.count >= 10
    }

    /// Nudges the flashes by less than half a frame so each one switches
    /// midway between two frames. Switching right on a frame would let
    /// tiny timing errors add or drop a lit frame.
    func centeringOffset(at t: TimeInterval, frame: TimeInterval) -> TimeInterval {
        let cycles = FlashTiming.cyclesCompleted(state: state, elapsed: t)
        let framesIn = (cycles - cycles.rounded(.down)) / state.hz / frame
        let shift = 0.5 - (framesIn - framesIn.rounded(.down))
        return shift * frame
    }
}
// ========== BLOCK 48: LightPacer (measuring the screen) - END ==========
