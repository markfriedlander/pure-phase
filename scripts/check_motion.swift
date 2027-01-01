//
//  check_motion.swift
//
//  Runs simulated sessions on simulated screens, using the app's own
//  LightPacer, FlashTiming and BreathMotion. Counts flashes and looks for
//  jumps in the breath. Run it with scripts/check_motion.sh.
//  "2.0" lines are the formulas that shipped in 2.0, for comparison.
//

import Foundation

@main
struct CheckMotion {
    static var failures = 0

    static func check(_ ok: Bool, _ what: String) {
        print((ok ? "  ok    " : "  FAIL  ") + what)
        if !ok { failures += 1 }
    }

    // MARK: Flashing

    /// One simulated session: what the light did on every frame.
    struct Run {
        var frames: [(t: Double, lit: Bool, doing: LightPacer.Doing)] = []

        /// `interval` gives the length of each frame, from its time.
        /// `dimAt` is when Dim Flashing Lights is turned on, if ever.
        init(_ state: BrainwaveState, minutes: Double, dimAt: Double = .infinity, interval: (Double) -> Double) {
            var pacer = LightPacer(state: state), t = 0.0031
            while t < minutes * 60 {
                if t >= dimAt { pacer.dimFlashingLights() }
                let lit = pacer.isLit(at: t)
                frames.append((t, lit, pacer.doing))
                t += interval(t)
            }
        }

        /// Seconds from each switch-on to the next, and the number of
        /// lit frames in each complete flash.
        var flashes: (gaps: [Double], litFrames: [Int]) {
            var gaps: [Double] = [], counts: [Int] = [], on: Double?, count = 0
            for k in 1..<frames.count {
                if frames[k].lit && !frames[k - 1].lit {
                    if let o = on { gaps.append(frames[k].t - o); counts.append(count) }
                    on = frames[k].t; count = 0
                }
                if frames[k].lit { count += 1 }
            }
            return (gaps, counts)
        }

        var last: LightPacer.Doing { frames.last!.doing }
        /// Times the light went on or off from time `t` on.
        func changes(from t: Double) -> Int {
            let f = frames.filter { $0.t >= t }
            return zip(f, f.dropFirst()).filter { $0.lit != $1.lit }.count
        }
    }

    /// Fewest and most flashes in any one-second stretch.
    static func perSecond(_ gaps: [Double]) -> (Int, Int) {
        var times = [0.0]
        for g in gaps { times.append(times.last! + g) }
        var low = Int.max, high = 0, j = 0
        for i in times.indices where times[i] + 1 <= times.last! {
            while j < times.count && times[j] < times[i] + 1 - 1e-6 { j += 1 }
            low = min(low, j - i); high = max(high, j - i)
        }
        return (low, high)
    }

    static func custom(_ hz: Double) -> BrainwaveState {
        let c = BrainwaveState.custom
        return BrainwaveState(id: c.id, displayName: "CUSTOM \(hz)", hz: hz, description: "", evidenceTier: c.evidenceTier,
                              sessionTint: c.sessionTint, allowTorch: true, driftEnabled: false, carrierHz: c.carrierHz)
    }

    static func flashing() {
        let minutes = 10.0
        let states = BrainwaveState.all.filter { $0.hasFlicker && !$0.isCustom } + [0.5, 25, 30, 30.5, 35, 40].map(custom)
        // Real screens are rarely exactly 60 or 120.
        for fps in [59.94, 60, 60.06, 119.88, 120, 120.12] {
            print("\nFLASHING, \(Int(minutes)) simulated minutes on a \(fps)-frame screen")
            for s in states {
                let run = Run(s, minutes: minutes) { _ in 1 / fps }
                let possible = 2 * s.hz <= fps * 1.005
                guard possible else {
                    check(run.last == .steadyScreenTooSlow && run.changes(from: 0) == 0, "\(s.displayName) \(s.hz): can't be shown, so steady; the light never changed")
                    continue
                }
                let (gaps, lit) = run.flashes, average = Double(gaps.count) / gaps.reduce(0, +)
                let (lo, hi) = perSecond(gaps)
                if s.driftEnabled {
                    check(lo >= 6 && hi <= 10 && run.last == .flashing, "\(s.displayName): \(lo) to \(hi) in any one second")
                } else {
                    let even = Set(lit).count == 1
                    check(abs(average - s.hz) < 0.002 * s.hz && run.last == .flashing, String(format: "%@ %.1f: average %.2f a second", s.displayName, s.hz, average))
                    check(even, "  same number of lit frames in every flash: \(Set(lit).sorted())")
                    check(gaps.max()! - gaps.min()! < 1.001 / fps, "  no two flashes differ by more than one frame")
                }
            }
        }
    }

    static func changingScreens() {
        print("\nSCREENS THAT CHANGE SPEED")
        let focus = BrainwaveState.focus
        let slowed = Run(focus, minutes: 10) { $0 < 300 ? 1.0 / 120 : 1.0 / 60 }
        let when = slowed.frames.first { $0.doing == .steadyScreenSlowed }!.t - 300
        check(when < 0.1 && slowed.changes(from: 300.1) == 0, String(format: "Focus, 120 drops to 60: steady %.0f thousandths of a second later, and stays steady", when * 1000))
        let back = Run(focus, minutes: 10) { $0 > 100 && $0 < 110 ? 1.0 / 60 : 1.0 / 120 }
        check(back.last == .steadyScreenSlowed && back.changes(from: 100.1) == 0, "Focus, 120 to 60 and back: does not start flashing again")
        let flicker = Run(focus, minutes: 2) { t in Int(t * 120) % 5 == 0 && t > 30 ? 1.0 / 60 : 1.0 / 120 }
        check(flicker.last == .steadyScreenSlowed, "Focus, one frame in five late: goes steady")
        let hitch = Run(focus, minutes: 10) { abs($0 - 200) < 0.005 ? 0.05 : 1.0 / 120 }
        check(hitch.last == .flashing, "Focus, one late frame: keeps flashing")
        let ramp = Run(focus, minutes: 1) { $0 < 0.8 ? 1.0 / 60 : 1.0 / 120 }
        check(ramp.last == .flashing, "Focus, screen takes a moment to speed up: flashes at 40")
        let calm = Run(.calm, minutes: 5) { $0 < 100 ? 1.0 / 120 : 1.0 / 60 }
        check(calm.last == .flashing && Set(calm.flashes.gaps.map { ($0 * 10).rounded() }) == [1], "Calm, 120 drops to 60: still a true 10")
        for run in [slowed, ramp, calm] {
            check(run.frames.filter { $0.t < 1 }.allSatisfy { $0.lit }, "steady for the first second")
        }
    }

    static func dimFlashingLights() {
        print("\nDIM FLASHING LIGHTS")
        for s in BrainwaveState.all where s.hasFlicker {
            let always = [60.0, 120].map { fps in Run(s, minutes: 10, dimAt: 0) { _ in 1 / fps } }
            let partway = [60.0, 120].map { fps in Run(s, minutes: 10, dimAt: 60) { _ in 1 / fps } }
            check(always.allSatisfy { $0.changes(from: 0) == 0 } && partway.allSatisfy { $0.changes(from: 60.01) == 0 },
                  "\(s.displayName): never flashes when it's on, and stops when it's turned on partway")
        }
    }

    /// Focus, frame by frame: # lit, . dark, = steady light.
    static func records() {
        print("\nFOCUS, FRAME BY FRAME (# lit, . dark, = steady light)")
        func show(_ name: String, _ run: Run, around t: Double) {
            let k = run.frames.firstIndex { $0.t >= t }!
            let row = run.frames[max(0, k - 36)..<min(run.frames.count, k + 36)]
            print("  \(name)\n    " + row.map { $0.doing != .flashing ? "=" : $0.lit ? "#" : "." }.joined())
        }
        let fast = Run(.focus, minutes: 10) { _ in 1.0 / 120 }
        let plain = Run(.focus, minutes: 10) { _ in 1.0 / 60 }
        let slowed = Run(.focus, minutes: 10) { $0 < 300 ? 1.0 / 120 : 1.0 / 60 }
        show("120 frames, as flashing begins", fast, around: fast.frames.first { $0.doing == .flashing }!.t)
        show("120 frames, five minutes in", fast, around: 300)
        show("60 frames, five minutes in", plain, around: 300)
        show("120 slowing to 60, at the change (middle of the row)", slowed, around: 300)
        let lit = fast.frames.filter { $0.doing == .flashing }
        print("  120 frames, whole session: \(lit.count) flashing frames, \(lit.filter(\.lit).count) lit, \(fast.flashes.gaps.count) flashes")
        print("  60 frames, whole session: light changed \(plain.changes(from: 0)) times")
        print("  120 slowing to 60: light changed \(slowed.changes(from: 300.1)) times in the five minutes after")
    }

    static func words() {
        print("\nWHAT THE SESSION SCREEN SAYS")
        for (state, doing) in [(BrainwaveState.focus, LightPacer.Doing.flashing), (.focus, .steadyScreenTooSlow), (.focus, .steadyScreenSlowed), (.focus, .steadyByRequest), (.smr, .flashing), (.prism, .flashing)] {
            print("  \(state.displayName): " + LightStatus.text(doing: doing, config: .default(for: state)))
        }
    }

    // MARK: Breath

    static func old2_0(_ p: BreathPattern, _ t: Double) -> (scale: Double, ring: Double, glow: Double) {
        let m = BreathMotion.at(elapsed: t, pattern: p)
        let e = m.phase < 0.5 ? 2 * m.phase * m.phase : 1 - pow(-2 * m.phase + 2, 2) / 2
        let glow = 0.18 + 0.05 * m.phase
        switch m.stageName {
        case "Inhale": return (0.4 + 0.6 * e, 1, glow)
        case "Exhale": return (1 - 0.6 * e, 1, glow)
        default:       return (1, 0.85 + 0.15 * sin(t * .pi), glow)
        }
    }

    static func breath() {
        let step = 1.0 / 60
        let short = BreathPattern(name: "Shortest custom", inhale: 1, inhaleHold: 0.5, exhale: 1, exhaleHold: 0.5)
        let odd = BreathPattern(name: "Odd custom", inhale: 3.5, inhaleHold: 2.5, exhale: 7, exhaleHold: 1)
        print("\nBREATH, frame by frame at 60 a second. Each row: size, ring brightness, glow.")
        for p in BreathPattern.presets + [short, odd] {
            print("\n\(p.name) \(p.inhale)/\(p.inhaleHold)/\(p.exhale)/\(p.exhaleHold)")
            var worst = (0.0, 0.0, 0.0), oldWorst = (0.0, 0.0, 0.0)
            var last = BreathMotion.at(elapsed: 0.004, pattern: p), lastOld = old2_0(p, 0.004)
            for k in 1...Int(600 / step) {
                let t = 0.004 + Double(k) * step
                let m = BreathMotion.at(elapsed: t, pattern: p), o = old2_0(p, t)
                worst = (max(worst.0, abs(m.ringScale - last.ringScale)), max(worst.1, abs(m.ringOpacity - last.ringOpacity)), max(worst.2, abs(m.glowOpacity - last.glowOpacity)))
                oldWorst = (max(oldWorst.0, abs(o.scale - lastOld.scale)), max(oldWorst.1, abs(o.ring - lastOld.ring)), max(oldWorst.2, abs(o.glow - lastOld.glow)))
                if m.stageName != last.stageName && t > p.cycleDuration && t < 2 * p.cycleDuration + 0.1 {
                    print("  \(last.stageName) to \(m.stageName)")
                    for j in -2...1 {
                        let u = t + Double(j) * step, a = BreathMotion.at(elapsed: u, pattern: p), b = old2_0(p, u)
                        print(String(format: "    2.0: %.3f  %.3f  %.4f     now: %.3f  %.3f  %.4f", b.scale, b.ring, b.glow, a.ringScale, a.ringOpacity, a.glowOpacity))
                    }
                }
                last = m; lastOld = o
            }
            print(String(format: "  biggest one-frame change, 2.0: %.3f %.3f %.4f   now: %.3f %.3f %.4f", oldWorst.0, oldWorst.1, oldWorst.2, worst.0, worst.1, worst.2))
            // Fastest honest movement: the middle of the shortest breath.
            check(worst.0 <= 1.2 * step / min(p.inhale, p.exhale) + 1e-9, "the ring never jumps in size")
            check(worst.1 < 0.03, "the ring never jumps in brightness")
            check(worst.2 <= 0.1 * step / min(p.inhale, p.exhale) + 1e-9, "the glow never jumps")
        }
    }

    static func main() {
        flashing()
        changingScreens()
        dimFlashingLights()
        records()
        words()
        breath()
        print(failures == 0 ? "\nALL CHECKS PASSED" : "\n\(failures) CHECKS FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
