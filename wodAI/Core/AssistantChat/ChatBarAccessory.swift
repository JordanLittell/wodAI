//
//  ChatBarAccessory.swift
//  wodAI
//
//  A button to the left of the coach chat's message field (the whiteboard
//  camera, and later others). The Workout page decides which ones there are,
//  so a new one is an entry in that list, not a change to the bar.
//

import Foundation

struct ChatBarAccessory: Identifiable {
    let id: String
    /// An SF Symbol.
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void
}
