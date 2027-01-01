// ========== BLOCK 5: SessionEngine - START ==========
//
//  SessionEngine.swift
//  NeuroLight
//
//  The single source of timing for an active session. Every visible and
//  audible output — flicker phase, breath phase, audio envelope, torch
//  pulse, progress ring — is computed mathematically from a single
//  elapsed-time number that this engine maintains via CADisplayLink.
//
//  Nothing else in the app keeps its own clock. Views observe the
//  published values; AudioEngine and TorchController are driven from
//  this engine's tick.
//
//  Lifecycle: start(config:onCompletion:) → stop().  No pause in v1.
//

import Foundation
import QuartzCore
import MediaAccessibility
import Observation
#if !targetEnvironment(macCatalyst)
import AVFoundation
#endif

@MainActor
@Observable
final class SessionEngine {

    // MARK: Outputs (observed by Views and downstream engines)

    private(set) var isRunning: Bool = false

    /// true ⇒ the light is on, false ⇒ black. Stays true while the
    /// light is steady. Decided by LightPacer.
    private(set) var flickerPhase: Bool = false

    /// Whether the light is flashing or steady, and why.
    private(set) var lightDoing: LightPacer.Doing = .measuring

    /// How bright the light layer is right now, fades included.
    var lightLevel: Double {
        guard flickerPhase else { return 0 }
        return lightDoing == .flashing ? brightness : brightness * steadyLevel
    }

    /// Where the breath is right now: stage, ring size, ring brightness
    /// and glow. See BreathMotion.
    private(set) var breath = BreathMotion()

    /// 0.0–1.0 within the current breath stage.
    var breathPhase: Double { breath.phase }

    /// Human-readable name of the current breath stage.
    var breathStageName: String { breath.stageName }

    /// 0.0–1.0 over the whole session. nil ⇒ Open mode (no end).
    private(set) var sessionProgress: Double? = nil

    /// 0.0–1.0 envelope multiplier covering fade-in (3 s) and
    /// fade-out (30 s). Multiply this into any visible/audible output.
    private(set) var brightness: Double = 0

    private(set) var elapsed: TimeInterval = 0

    /// Seconds remaining; nil in Open mode.
    private(set) var remaining: TimeInterval? = nil

    // MARK: Owned sub-engines

    let audio = AudioEngine()
    let driftAudio = DriftAudioEngine()
    let torch = TorchController()

    /// True when the active session uses the DRIFT/BLOOM audio engine
    /// rather than the 1.0 buffer-based AudioEngine. Set once at start
    /// based on the session config's state.
    private var usingDriftAudio: Bool = false

    // MARK: Internal state

    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private var config: SessionConfig?
    private var totalDuration: TimeInterval? = nil
    private var completionHandler: (() -> Void)?
    private var lastTorchPhase: Bool = false
    private var pacer: LightPacer?

    private(set) var isPaused: Bool = false
    private var pausedElapsed: TimeInterval = 0
    private var interruptionObserver: NSObjectProtocol?

    private let fadeInDuration: TimeInterval = 3
    private let fadeOutDuration: TimeInterval = 30

    /// A light that is lit half the time looks about half as bright, so
    /// a steady one is turned down to match. 0.73 on screen is about
    /// half the light.
    private let steadyLevel: Double = 0.73

    init() {
        registerInterruptionObserver()
    }
    // No deinit observer cleanup — the [weak self] capture in the
    // observer closure makes a dangling reference safe; SessionEngine
    // outlives the SessionView and is owned by it, so the observer is
    // freed when the view is dismissed.

    // MARK: Lifecycle

    func start(config: SessionConfig, onCompletion: (() -> Void)? = nil) {
        stop()

        self.config = config
        self.completionHandler = onCompletion
        self.totalDuration = config.duration.minutes.map { $0 * 60 }
        self.startTime = CACurrentMediaTime()
        self.elapsed = 0
        self.brightness = 0
        self.flickerPhase = false
        self.breath = BreathMotion()
        self.sessionProgress = totalDuration == nil ? nil : 0
        self.remaining = totalDuration
        self.lastTorchPhase = false
        self.lightDoing = .measuring
        self.pacer = config.state.hasFlicker ? LightPacer(state: config.state) : nil
        checkDimFlashingLights()
        self.isRunning = true

        // Audio engine selection. DRIFT and BLOOM use the new real-time
        // synthesis engine (DriftAudioEngine.swift); everything else
        // uses the 1.0 buffer-based AudioEngine.
        usingDriftAudio = config.state.usesDriftAudioEngine
        if usingDriftAudio {
            // DRIFT/BLOOM read their per-layer toggles and carrier
            // frequency directly from UserDefaults — these settings
            // are shared between the two states (same shared config
            // screen) and aren't carried in SessionConfig (which
            // belongs to the 1.0 AudioEngine surface).
            let d = UserDefaults.standard
            let layerBC = d.object(forKey: StorageKey.driftBloomLayerBreathingCarrier) as? Bool
                ?? StorageDefault.driftBloomLayerBreathingCarrier
            let layerPD = d.object(forKey: StorageKey.driftBloomLayerPhaseDrift) as? Bool
                ?? StorageDefault.driftBloomLayerPhaseDrift
            let layerHS = d.object(forKey: StorageKey.driftBloomLayerHarmonicShimmer) as? Bool
                ?? StorageDefault.driftBloomLayerHarmonicShimmer
            let carrier = d.object(forKey: StorageKey.driftBloomCarrierHz) as? Double
                ?? StorageDefault.driftBloomCarrierHz
            driftAudio.start(
                carrierHz: carrier,
                isochronicHz: config.state.hz,
                layerBreathingCarrier: layerBC,
                layerPhaseDrift: layerPD,
                layerHarmonicShimmer: layerHS
            )
        } else if config.needsAudio {
            // Start the 1.0 AudioEngine if ANY audio layer is wanted —
            // isochronic tone, ambient texture, or breathwork cues.
            // Earlier this gated only on `audioEnabled` (the iso flag),
            // which silently broke breathwork mode where iso is off but
            // cues should still play.
            audio.start(config: config)
        }

        startDisplayLink()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        torch.forceOff()
        audio.stop()
        driftAudio.stop()
        usingDriftAudio = false
        isRunning = false
        isPaused = false
        flickerPhase = false
        brightness = 0
        config = nil
        totalDuration = nil
        completionHandler = nil
        pacer = nil
    }

    // MARK: Pause / resume — for audio session interruptions

    /// Suspend the entire session: stop the display link (no more
    /// flicker math), force the torch off, pause audio. Called when an
    /// AVAudioSession interruption begins (phone call, Siri, another
    /// app starts playing). Brightness goes to 0 so the screen reads
    /// as black during the interruption, not frozen on the last frame.
    func pauseForInterruption() {
        guard isRunning, !isPaused else { return }
        pausedElapsed = elapsed
        displayLink?.invalidate()
        displayLink = nil
        torch.forceOff()
        lastTorchPhase = false
        if usingDriftAudio {
            driftAudio.pauseForInterruption()
        } else {
            audio.pauseForInterruption()
        }
        flickerPhase = false
        brightness = 0
        isPaused = true
    }

    /// Resume after an interruption ends with iOS suggesting resume.
    /// Adjusts startTime so the elapsed counter picks up exactly where
    /// it paused — no jump in audio buffer or breath cycle position.
    func resumeFromInterruption() {
        guard isRunning, isPaused else { return }
        startTime = CACurrentMediaTime() - pausedElapsed
        pacer?.skipGap()
        checkDimFlashingLights()
        startDisplayLink()
        if usingDriftAudio {
            driftAudio.resumeFromInterruption()
        } else {
            audio.resumeFromInterruption()
        }
        isPaused = false
    }

    private func registerInterruptionObserver() {
        #if !targetEnvironment(macCatalyst)
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            // Only the two numbers cross over, not the notification.
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleInterruption(type: type, options: options ?? 0)
            }
        }
        #endif
    }

    private func handleInterruption(type typeRaw: UInt?, options optionsRaw: UInt) {
        #if !targetEnvironment(macCatalyst)
        guard let typeRaw,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
            return
        }

        switch type {
        case .began:
            pauseForInterruption()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume) {
                resumeFromInterruption()
            }
        @unknown default:
            break
        }
        #endif
    }

    // MARK: Dim Flashing Lights

    /// Respects Dim Flashing Lights in Settings > Accessibility (under
    /// Display & Text Size on Mark's iPhone, December 2026).
    /// Checked when a session starts or resumes; the session views call
    /// this too when the setting changes.
    func checkDimFlashingLights() {
        guard MADimFlashingLightsEnabled(), var p = pacer else { return }
        p.dimFlashingLights()
        lightDoing = p.doing
        pacer = p
    }

    // MARK: Tick (one call per display refresh)

    private func startDisplayLink() {
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        // Above 30 flashes a second needs more than 60 frames. Ask for a
        // fast screen's full speed; LightPacer checks whether it came.
        if let state = config?.state, state.hasFlicker, FlashTiming.topSpeed(of: state) > 30 {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard isRunning, !isPaused, let config = config else { return }

        // The moment this frame will be on screen, not the moment this
        // code happens to run.
        let t = max(0, link.targetTimestamp - startTime)
        elapsed = t
        brightness = computeBrightness(elapsed: t, total: totalDuration)

        if var p = pacer {
            flickerPhase = p.isLit(at: t)
            if lightDoing != p.doing { lightDoing = p.doing }
            pacer = p
        }

        // Breathe, Drift and Bloom always show the ring, so always move it.
        if config.breathEnabled || config.state.usesBreathStyleRendering {
            breath = BreathMotion.at(elapsed: t, pattern: config.breathPattern)
        }

        #if DEBUG
        FrameRecorder.shared.note(elapsed: t, due: link.targetTimestamp,
                                  lit: flickerPhase, brightness: brightness, breath: breath)
        #endif

        if let total = totalDuration {
            sessionProgress = min(t / total, 1.0)
            remaining = max(total - t, 0)
        } else {
            sessionProgress = nil
            remaining = nil
        }

        // Push fade envelope to whichever audio engine is active.
        // Float volume on the mixer; same value drives both engines.
        if usingDriftAudio {
            driftAudio.setEnvelope(brightness)
        } else {
            audio.setEnvelope(brightness)
        }

        // Drive the torch only on edges (avoid hammering the hardware).
        if config.torchEnabled && torch.isAvailable {
            // Never for a steady light, or a mode without flashing.
            let shouldFire = lightDoing == .flashing
                && flickerPhase && brightness > 0.05
            if shouldFire != lastTorchPhase {
                torch.setOn(shouldFire)
                lastTorchPhase = shouldFire
            }
        }

        // Natural completion.
        if let total = totalDuration, t >= total {
            let handler = completionHandler
            stop()
            handler?()
        }
    }

    // MARK: Math

    /// Brightness ramps in over fadeInDuration, sits at 1.0, and ramps
    /// out over fadeOutDuration before a timed session ends. In Open
    /// mode the fade-out is skipped (the user controls the end).
    private func computeBrightness(elapsed t: TimeInterval, total: TimeInterval?) -> Double {
        if t < fadeInDuration {
            return max(0, t / fadeInDuration)
        }
        if let total = total, total > fadeInDuration + fadeOutDuration {
            let timeLeft = total - t
            if timeLeft < fadeOutDuration {
                return max(0, timeLeft / fadeOutDuration)
            }
        }
        return 1
    }
}
// ========== BLOCK 5: SessionEngine - END ==========
