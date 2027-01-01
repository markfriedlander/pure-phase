# Pure Phase

A free iOS app that uses synchronized light flicker, isochronic audio tones, and breath pacing to guide the user toward focus, calm, or sleep states. Also includes a flicker-free breathwork mode.

No subscriptions. No accounts. No analytics. No content library. Everything runs on-device. Source code is here.

**Safety.** Pure Phase uses rapid, rhythmic flashing light. No mode in this app is safe for people who are photosensitive or have a history of epilepsy or seizures. That includes Breathe, Drift, and Bloom. If this applies to you, please do not use Pure Phase. You can be photosensitive without knowing it. If you feel unwell, stop right away. A warning also gates the first launch.

## What the light really does

**Matching the speed on the label doesn't make the flashing safe.** Most modes flash at speeds that can trigger seizures in photosensitive people. That is how the app is designed, so please take the warning above seriously.

A screen needs at least two frames for every flash. Each session starts with a steady light while the app measures the screen. Then:

- **If the screen can show the set speed,** the light flashes at that speed. Focus needs a screen that runs at 80 frames a second or more, such as a 120 Hz ProMotion display, to show 40 flashes a second.
- **If it can't,** the light stays steady, the sound carries on, and the app says why. This is what Focus does on a 60 Hz screen.
- **If the screen slows down during a session,** in Low Power Mode for example, the light goes steady and stays steady until the session ends.
- **If Dim Flashing Lights is on** in the device's Accessibility settings, no mode flashes the screen or the flashlight.

**What has been checked.** On an iPhone 18 Pro Max, the app's own frame record showed Focus at 40 flashes a second, a steady light in Low Power Mode, and PRISM at 7 to 10 flashes in any one second. The record shows what the app sent to the screen, not light measured coming off it. `scripts/check_motion.sh` runs the same code on simulated screens.

On an Apple TV 4K, the warning fit the screen, and every mode ran smoothly and said what it could do. Focus kept a steady light, as it should on a 60 Hz picture. That was judged by eye; no frame record was taken there.

**What hasn't.** The light hasn't been checked on an iPad or a Mac.

**Not tested yet.** If a phone call or another app interrupts a session, the screen can stay black afterward. A tap should bring the session back.

## What it does

Four modes on the home screen:

- **BREATHE** — Animated breath ring, optional audio cues at each phase. No flicker.
- **FOCUS** — 40 Hz visual flicker + isochronic audio. On screens too slow for 40 Hz, the light is steady. Gamma range. Associated with sustained attention in research literature.
- **CALM** — 10 Hz visual flicker + isochronic audio. Alpha range. Associated with relaxed alert states.
- **SLEEP** — 2 Hz visual flicker + isochronic audio. Delta range. The flashlight is optional. It pulses through closed eyelids, so the safety warning applies with eyes closed too.

An **Advanced** screen exposes Theta, SMR, PRISM, Drift, Bloom, Void, and a fully Custom state with user-set Hz (0.5–40) and carrier frequency (80–440 Hz). Custom breath patterns are supported with independent inhale, hold-in, exhale, and hold-out durations.

## How to use

On the home screen:

- **Tap** any tile to start a session immediately using the last-saved settings.
- **Hold** any tile (about half a second) to open the configuration screen for that mode — duration, audio levels, breath pattern, color flash, torch.

During a session:

- Tap anywhere to reveal the timer and an exit button. They auto-hide after 3 seconds.
- The session fades in over 3 seconds and out over 30 seconds at the end (except in Open mode, which has no fixed end).

Open the **Restore Defaults** button at the bottom of any session config screen to reset all settings to recommended starting values.

## How the code is organized

Standard SwiftUI app, iOS 17+, also runs on Mac via Catalyst. Source tree:

```
NeuroLight/                    (folder kept under original codename)
├── App/
│   └── NeuroLightApp.swift    Entry point; starts the debug HTTP server in DEBUG builds
├── Models/
│   ├── BrainwaveState.swift   Every mode (flashing: Focus, Calm, Sleep, Theta, SMR, PRISM, Void, Custom; not flashing: Breathe, Drift, Bloom)
│   ├── BreathPattern.swift    Four presets (Coherence, 4-7-8, Box, Slow Wave) + runtime Custom pattern
│   ├── BreathMotion.swift     Size, brightness and glow of the breath ring
│   ├── LightStatus.swift      The sentences that say what the light is doing
│   ├── SafetyWarning.swift    The first-launch warning
│   └── SessionConfig.swift    Full session configuration (state, duration, audio, breath, torch, color)
├── Engine/
│   ├── SessionEngine.swift    Master clock — single CADisplayLink drives all timing
│   ├── LightPacer.swift       Measures the screen; flashes only at speeds it can show
│   ├── FlashTiming.swift      When the light is on, for any speed
│   ├── AudioEngine.swift      AVAudioEngine; isochronic tone, ambient texture, breath cues, all procedurally synthesized
│   ├── TorchController.swift  AVCaptureDevice torch; safe no-op on Catalyst
│   ├── AutomationBus.swift    Coordination between views and the debug HTTP server
│   ├── AutomationServer.swift Debug-only HTTP server (port 8770) for testing and screenshot capture
│   └── AutomationHTTP.swift   Minimal HTTP/1.1 parser — no third-party dependencies
├── Views/
│   ├── OnboardingView.swift   First-launch warning, gated by an actual checkbox
│   ├── HomeView.swift         Four tiles, single-tap-start / long-press-config gestures
│   ├── AdvancedView.swift     Advanced states + Custom Hz / carrier sliders
│   ├── SessionConfigView.swift  Pre-session settings, persisted via @AppStorage
│   ├── SessionView.swift      Full-bleed flicker, breath ring overlay, edge progress
│   ├── BreathGuideView.swift  Centered cream ring with warm halo
│   └── Components/            IntentTileView, GradientProgressRing, TileGesture
└── Utilities/
    ├── AppStorage+Keys.swift  Centralized persistence key constants
    └── Layout.swift           Single content max-width constant for iPad/Mac layout
```

### Key engineering decisions

**One clock.** A single CADisplayLink in `SessionEngine` drives flicker phase, breath phase, fade envelope, and audio pulse timing. No view or sub-engine has its own timer. This is what keeps light, sound, and breath from drifting apart over a session.

**Math, not callbacks.** Each frame works out how many flashes should have happened by the moment it reaches the screen, so timing errors never build up. PRISM's speed changes, so its flashes are added up along the way. `LightPacer` measures the screen and decides whether the light may flash at all. See [What the light really does](#what-the-light-really-does).

**Procedural audio.** All audio is synthesized at session start — no audio files, no licensing, small binary. Isochronic tone is an audible carrier (carrier Hz, e.g. 220 Hz) amplitude-modulated at the brainwave Hz with soft-edged pulses. Pink noise uses Voss-McCartney; brown noise is leaky integration; drone is a sustained low sine. Buffer lengths are chosen so loop boundaries fall on zero crossings.

**Audio interruption.** When a phone call or other audio app interrupts, `SessionEngine` pauses the display link, forces the torch off, sets brightness to 0, and pauses audio together. On resume, it adjusts the start time so elapsed continues seamlessly — no jump in breath cycle or audio buffer position.

**Persistence.** All user settings are stored via `@AppStorage` (UserDefaults under the hood). The app collects nothing else. No network calls in production builds.

**Multi-platform.** iPhone is primary. iPad and Mac (via Catalyst) are supported with a shared content layout — tiles and config views are capped at 560 pt wide and centered on larger displays. The session experience itself is full-bleed on every screen size. The torch UI is hidden entirely on Mac and on iPhones without torch hardware.

### Debug HTTP automation server

In `Debug` builds only, the app runs a small HTTP server on port 8770 that exposes the full UI as an API:

- `GET /state` — current screen, engine state, audio diagnostics, session config, breath cue history, registered actions, all persisted settings
- `GET /screenshot` — PNG of the current key window
- `POST /tap {id}` — fire any registered accessibility identifier (any home tile, any config control, exit, etc.)
- `POST /set {key, value}` — write any AppStorage key
- `POST /navigate {to}` — push to home, advanced, or any state's config screen
- `POST /session/start {state, duration?, audioEnabled?, ...}` — launch a fully specified session
- `POST /session/stop` — end the current session
- `POST /frames/start` and `GET /frames` — record what every frame of a session showed
- `POST /reset-onboarding` and `POST /onboarding/accept` — onboarding state control
- `GET /help` — endpoint listing

This layer is stripped entirely from Release builds. It is used during development for verification and regression checks.

## How to build and run

Open `NeuroLight.xcodeproj` in Xcode (16 or later). Select the `NeuroLight` scheme. Build and run.

```bash
# iOS Simulator
xcodebuild -project NeuroLight.xcodeproj -scheme NeuroLight \
  -destination 'generic/platform=iOS Simulator' -configuration Debug build

# Mac Catalyst
xcodebuild -project NeuroLight.xcodeproj -scheme NeuroLight \
  -destination 'platform=macOS,variant=Mac Catalyst' -configuration Debug build
```

To install on a physical device, you'll need to set your own development team in the project's Signing & Capabilities tab. The bundle identifier is `com.MarkFriedlander.PurePhase`.

The Xcode project folder is named `NeuroLight/` and contains a `NeuroLightApp` struct. These predate the rename and are kept under their original names because changing them would create churn for no user-visible benefit. The product, the bundle identifier, and the display name are all "Pure Phase".

## Privacy

Pure Phase collects nothing, transmits nothing, stores nothing on a server. All settings are local. The full privacy policy is at https://markfriedlander.github.io/pure-phase/privacy.html.

## Support

User-facing support documentation is at https://markfriedlander.github.io/pure-phase/support.html.

For questions or feedback: appsbymarkf@gmail.com

## Status

Not distributed on the App Store. The source is here for anyone who wants to build it.

## License

The source code in this repository is released under the **MIT License**. See [LICENSE](LICENSE) for the full text. In short: do anything you want with the code, just keep the copyright notice intact, and don't expect a warranty.

The name **Pure Phase**, the app icon (warm radial pulse), and the visual identity (warm-amber-on-black aesthetic, "PURE PHASE" wordmark) are not covered by the MIT license — those are project branding. If you fork this code to ship your own app, please use a different name and a different icon. The MIT terms cover the code, not the brand.
