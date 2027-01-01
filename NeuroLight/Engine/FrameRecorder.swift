// ========== BLOCK 46: FrameRecorder - START ==========
//
//  FrameRecorder.swift
//  NeuroLight
//
//  Debug-only. Notes what every frame of a running session showed, so
//  flashes can be counted and the breath checked frame by frame instead
//  of judged by eye. Started and read through AutomationServer
//  (POST /frames/start, GET /frames). Compiled out of Release entirely.
//

#if DEBUG

import Foundation

@MainActor
final class FrameRecorder {
    static let shared = FrameRecorder()

    /// An hour at 60 frames a second; stops there rather than growing.
    private let limit = 216_000
    private var isRecording = false
    private var rows: [String] = []

    func start() {
        rows = ["elapsed,due,lit,brightness,stage,scale,ringOpacity,glow"]
        isRecording = true
    }

    /// `due` is when the screen will show this frame.
    func note(elapsed: Double, due: Double, lit: Bool, brightness: Double, breath: BreathMotion) {
        guard isRecording, rows.count < limit else { return }
        rows.append(String(format: "%.5f,%.5f,%d,%.4f,%@,%.5f,%.5f,%.5f",
                           elapsed, due, lit ? 1 : 0, brightness, breath.stageName,
                           breath.ringScale, breath.ringOpacity, breath.glowOpacity))
    }

    func csv() -> String { rows.joined(separator: "\n") }
}

#endif
// ========== BLOCK 46: FrameRecorder - END ==========
