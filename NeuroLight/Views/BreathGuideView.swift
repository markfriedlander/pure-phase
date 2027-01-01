// ========== BLOCK 13: BreathGuideView - START ==========
//
//  BreathGuideView.swift
//  NeuroLight
//
//  A single warm ring that expands on inhale and contracts on exhale,
//  with a slow inner shimmer during hold phases. It only draws: the
//  size and brightness for each moment come from BreathMotion.
//

import SwiftUI

struct BreathGuideView: View {
    let motion: BreathMotion
    let tint: SessionTint
    var enlarged: Bool = false  // breathwork mode — bigger, fuller ring

    /// Cream — warm enough to belong to the palette, bright enough to
    /// stay visible whether the flicker is in its on or off phase.
    private static let creamStroke = Color(red: 1.0, green: 0.949, blue: 0.863)

    var body: some View {
        let size: CGFloat = enlarged ? 320 : 240
        let lineWidth: CGFloat = enlarged ? 2.8 : 2.2
        let haloLineWidth: CGFloat = enlarged ? 92 : 70
        let labelOffset: CGFloat = enlarged ? 220 : 160

        // Mark prefers this stroke+blur halo (May 2026). Keep the look.
        ZStack {
            // Warm halo — same color world as the active state, so the
            // ring still feels like it belongs.
            Circle()
                .stroke(
                    RadialGradient(
                        colors: [tint.startColor.opacity(enlarged ? 0.42 : 0.32), .clear],
                        center: .center, startRadius: 1, endRadius: 220
                    ),
                    lineWidth: haloLineWidth
                )
                .blur(radius: enlarged ? 18 : 14)

            // The ring itself — cream, never the same color as the
            // flicker, so it stays distinct on every frame.
            Circle()
                .stroke(BreathGuideView.creamStroke.opacity(0.92), lineWidth: lineWidth)
                .shadow(color: BreathGuideView.creamStroke.opacity(0.45), radius: enlarged ? 6 : 4)
        }
        .frame(width: size, height: size)
        .scaleEffect(motion.ringScale)
        .opacity(motion.ringOpacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Breath guide")
        .accessibilityValue(motion.stageName.isEmpty ? "Starting" : motion.stageName)
        // No implicit .animation here — the engine produces a fresh
        // scale every CADisplayLink tick (60–120 Hz). An ease-in-out
        // animation per frame causes the SwiftUI animation system to
        // continually start a new 0.18 s tween that the next frame
        // immediately invalidates, which manifests as a stutter at the
        // top and bottom of the breath cycle. Direct render = smooth.
        .overlay(
            Text(motion.stageName.uppercased())
                .font(.system(size: enlarged ? 13 : 11, weight: .medium))
                .tracking(5)
                .foregroundColor(BreathGuideView.creamStroke.opacity(0.7))
                .offset(y: labelOffset)
        )
    }
}
// ========== BLOCK 13: BreathGuideView - END ==========
