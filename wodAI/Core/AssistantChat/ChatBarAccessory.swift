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
    /// A callout pointing at the button until it's first used or dismissed,
    /// so what it does isn't a guess.
    var hint: String? = nil
    let action: () -> Void

    /// Where "this hint was seen" is kept.
    var hintSeenKey: String { "assistant.accessoryHintSeen.\(id)" }

    /// The whiteboard scanner: point the camera at the gym's board to import
    /// its workout.
    static func whiteboardCamera(action: @escaping () -> Void) -> ChatBarAccessory {
        ChatBarAccessory(
            id: "whiteboard",
            systemImage: "camera.viewfinder",
            accessibilityLabel: "Scan a whiteboard to import a workout",
            hint: "Scan your gym's whiteboard to import the workout",
            action: action
        )
    }
}

/// Whether an accessory's hint still shows. Kept in UserDefaults, so a hint
/// seen once stays gone.
struct ChatBarHints {
    var defaults: UserDefaults = .standard

    func shows(_ accessory: ChatBarAccessory) -> Bool {
        accessory.hint != nil && !defaults.bool(forKey: accessory.hintSeenKey)
    }

    func markSeen(_ accessory: ChatBarAccessory) {
        defaults.set(true, forKey: accessory.hintSeenKey)
    }
}
