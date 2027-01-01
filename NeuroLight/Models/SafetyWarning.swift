// ========== BLOCK 45: SafetyWarning - START ==========
//
//  SafetyWarning.swift
//  NeuroLight
//
//  The words of the first-launch warning, for iPhone, iPad and Apple TV.
//  Mark approved this wording in December 2026. It says no mode is safe
//  for photosensitive people. Do not soften it, or promise anywhere that
//  a mode is safe, without asking him.
//
//  If the wording changes in a way people must see again, raise the
//  number in StorageKey.hasSeenOnboarding.
//

import SwiftUI

enum SafetyWarning {

    /// Bright enough to read on black (5.4 to 1; 4.5 is the minimum).
    static let color = Color(hex: 0xE0503F)

    static let text = [whoMustNotUseIt, alsoNotFor, bystanders, whereToUseIt]
        .joined(separator: "\n\n")

    private static let whoMustNotUseIt = "Pure Phase uses rapid, rhythmic flashing light. No mode in this app is safe for people who are photosensitive or have a history of epilepsy or seizures. That includes Breathe, Drift, and Bloom. If this applies to you, please do not use Pure Phase. You can be photosensitive without knowing it. If you feel unwell, stop right away."

    private static let alsoNotFor = "It is also not designed for people with vestibular disorders or motion sensitivity."

    #if os(tvOS)
    private static let bystanders = "On a TV, the flashing can fill the room. Everyone there is exposed, not just the person holding the remote. Make sure they know about this warning before you start."
    #else
    private static let bystanders = "Anyone else in the room can see the flashing too. Make sure they know about this warning before you start."
    #endif

    private static let whereToUseIt = "Do not use Pure Phase while driving or operating machinery. Always use it in a safe, seated environment. This is not a medical device and makes no medical claims."
}
// ========== BLOCK 45: SafetyWarning - END ==========
