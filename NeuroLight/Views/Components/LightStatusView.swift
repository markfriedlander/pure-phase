// ========== BLOCK 50: LightStatusView - START ==========
//
//  LightStatusView.swift
//  NeuroLight
//
//  Shows the LightStatus sentence at the bottom of a session for a few
//  seconds when it appears or changes, and whenever `pinned` is true
//  (on iPhone and iPad, while the tapped-up controls are showing).
//

import SwiftUI

struct LightStatusView: View {
    let text: String
    var pinned: Bool = false
    var fontSize: CGFloat = 14

    @State private var isShowing = true

    /// The breath ring's cream on the deep ember brown Bloom uses.
    private static let cream = Color(red: 1.0, green: 0.949, blue: 0.863)
    private static let ember = Color(hex: 0x4A1810)
    private static let amber = Color(hex: 0xF5A623)

    var body: some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: fontSize, weight: .medium))
                .tracking(fontSize * 0.03)
                .lineSpacing(fontSize * 0.25)
                .multilineTextAlignment(.center)
                .foregroundColor(Self.cream)
                .padding(.horizontal, fontSize * 1.5)
                .padding(.vertical, fontSize * 0.9)
                // Solid, so the words stay readable over a flashing light.
                .background(Self.ember, in: shape)
                .overlay(shape.strokeBorder(Self.amber.opacity(0.35), lineWidth: 1))
                .padding(.horizontal, 24)
                .padding(.bottom, fontSize * 2.5)
                .accessibilityIdentifier("session.lightStatus")
        }
        .opacity(isShowing || pinned ? 1 : 0)
        .animation(.easeInOut(duration: 0.6), value: isShowing || pinned)
        .allowsHitTesting(false)
        // Starts again whenever the sentence changes.
        .task(id: text) {
            isShowing = true
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { isShowing = false }
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: fontSize * 1.5, style: .continuous)
    }
}
// ========== BLOCK 50: LightStatusView - END ==========
