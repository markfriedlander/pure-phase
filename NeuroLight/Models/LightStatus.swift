// ========== BLOCK 49: LightStatus - START ==========
//
//  LightStatus.swift
//  NeuroLight
//
//  The sentence on the session screen that says what the light is
//  really doing. It must always be true: change it with LightPacer.
//

import Foundation

nonisolated enum LightStatus {

    static func text(doing: LightPacer.Doing, config: SessionConfig) -> String {
        let speed = number(config.state.hz)
        switch doing {
        case .measuring:
            return "Steady light while the screen is measured."
        case .flashing:
            guard config.state.driftEnabled else { return "Flashing \(speed) times a second." }
            let low = number(config.state.hz * (1 - FlashTiming.wobbleDepth))
            let high = number(config.state.hz * (1 + FlashTiming.wobbleDepth))
            return "Flashing between \(low) and \(high) times a second."
        case .steadyScreenTooSlow:
            return "Steady light. This screen can't show \(speed) flashes a second." + rest(config, speed)
        case .steadyScreenSlowed:
            return "Steady light. The screen slowed down and can't show \(speed) flashes a second now." + rest(config, speed)
        case .steadyByRequest:
            return "Steady light, because Dim Flashing Lights is on in Settings." + rest(config, speed)
        }
    }

    /// What still happens, or doesn't, when the light is steady.
    private static func rest(_ config: SessionConfig, _ speed: String) -> String {
        var text = ""
        if config.audioEnabled { text += " The sound still pulses at \(speed)." }
        if config.torchEnabled { text += " The flashlight stays off." }
        return text
    }

    /// 40, 13.5, 9.6: no needless ".0".
    private static func number(_ x: Double) -> String {
        let rounded = (x * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }
}
// ========== BLOCK 49: LightStatus - END ==========
