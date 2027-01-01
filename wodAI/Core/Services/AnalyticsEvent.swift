//
//  AnalyticsEvent.swift
//  wodAI
//
//  The product events the app sends to PostHog, named and shaped in one
//  place so a typo can't start a new event. Properties are ids and counts
//  only: never what anyone typed, never anything from Apple Health.
//

import Foundation

enum AnalyticsEvent: Equatable {
    /// The coach chat opened from the Workout page.
    case assistantOpened
    /// An option that counted (the first tap of a turn), by its id
    /// ("whiteboard", "program_week", "reply-1", "pick_days").
    case assistantOptionTapped(option: String, flow: String?)
    /// A conversation turn sent to the coach; `number` counts from 1 per chat.
    case assistantTurn(flow: String?, number: Int, isRetry: Bool)
    /// The Workout page ran what the chat ended on: one of the coach's actions
    /// or a client option ("generate_session", "plan_week",
    /// "open_whiteboard_scanner", "open_create_sheet").
    case assistantFlowCompleted(flow: String?, action: String)
    /// A turn ended in an error ("server", "stalled", "network").
    case assistantFlowFailed(flow: String?, reason: String)
    /// The chat closed. `stage` is how far it got: "greeting" (nothing tapped
    /// or sent), "chatting", "error" (it ended on an error) or "handed_off".
    case assistantClosed(flow: String?, stage: String, turns: Int)
    /// A workout preview finished streaming into the chat; `revision` is 0
    /// for the first, then 1, 2… for each change asked for.
    case assistantPreviewShown(flow: String?, revision: Int)
    /// The athlete accepted a preview (button or in words) and it saved.
    case assistantPreviewAccepted(flow: String?, revision: Int)
    /// The athlete corrected an item on Your training ("focus", "habit",
    /// "avoid"); `changedLength` when they changed a focus block's length.
    case memoryEdited(kind: String, changedLength: Bool)
    /// The athlete took an item off Your training (a focus ends).
    case memoryRemoved(kind: String)
    /// A metcon came on screen (the feed's current card, or a saved one opened).
    case metconViewed(MetconEventInfo)
    /// The athlete moved on from a feed card, after `secondsOnCard`.
    case metconSkipped(MetconEventInfo, secondsOnCard: Int)
    /// A metcon was bookmarked (`saved`) or un-bookmarked, once the server had it.
    case metconSaved(MetconEventInfo, saved: Bool)
    /// The athlete pressed Start (the get-ready countdown began).
    case metconStarted(MetconEventInfo)
    /// A result saved. `withScore` is false when they skipped entering one.
    case metconCompleted(MetconEventInfo, durationSeconds: Int?, rpe: Int?, withScore: Bool)
    /// The feed's filters changed: the new tag selection (names) and
    /// "Has movement" picks (exercise ids).
    case feedFilterChanged(filterTags: [String], movementIds: [Int])
    /// The athlete excluded a movement from its movement page (or undid it).
    case movementExcluded(exerciseId: Int, source: String)
    case movementIncluded(exerciseId: Int, source: String)
    /// The athlete said they don't have a piece a metcon needs (or undid it).
    case equipmentRemoved(equipmentId: Int, source: String)
    case equipmentRestored(equipmentId: Int, source: String)

    var name: String {
        switch self {
        case .assistantOpened: return "assistant_opened"
        case .assistantOptionTapped: return "assistant_option_tapped"
        case .assistantTurn: return "assistant_turn"
        case .assistantFlowCompleted: return "assistant_flow_completed"
        case .assistantFlowFailed: return "assistant_flow_failed"
        case .assistantClosed: return "assistant_closed"
        case .assistantPreviewShown: return "assistant_preview_shown"
        case .assistantPreviewAccepted: return "assistant_preview_accepted"
        case .memoryEdited: return "memory_edited"
        case .memoryRemoved: return "memory_removed"
        case .metconViewed: return "metcon_viewed"
        case .metconSkipped: return "metcon_skipped"
        case let .metconSaved(_, saved): return saved ? "metcon_saved" : "metcon_unsaved"
        case .metconStarted: return "metcon_started"
        case .metconCompleted: return "metcon_completed"
        case .feedFilterChanged: return "feed_filter_changed"
        case .movementExcluded: return "movement_excluded"
        case .movementIncluded: return "movement_included"
        case .equipmentRemoved: return "equipment_removed"
        case .equipmentRestored: return "equipment_restored"
        }
    }

    /// Without the flow when there's none (the athlete typed before tapping).
    var properties: [String: AnyHashable] {
        var properties: [String: AnyHashable]
        let flow: String?
        switch self {
        case .assistantOpened:
            return [:]
        case let .assistantOptionTapped(option, f):
            properties = ["option": option]
            flow = f
        case let .assistantTurn(f, number, isRetry):
            properties = ["turn": number, "retry": isRetry]
            flow = f
        case let .assistantFlowCompleted(f, action):
            properties = ["action": action]
            flow = f
        case let .assistantFlowFailed(f, reason):
            properties = ["reason": reason]
            flow = f
        case let .assistantClosed(f, stage, turns):
            properties = ["stage": stage, "turns": turns]
            flow = f
        case let .assistantPreviewShown(f, revision), let .assistantPreviewAccepted(f, revision):
            properties = ["revision": revision]
            flow = f
        case let .memoryEdited(kind, changedLength):
            return ["kind": kind, "changed_length": changedLength]
        case let .memoryRemoved(kind):
            return ["kind": kind]
        case let .metconViewed(info), let .metconStarted(info), let .metconSaved(info, _):
            return info.properties
        case let .metconSkipped(info, seconds):
            return info.properties.merging(["seconds_on_card": seconds]) { $1 }
        case let .metconCompleted(info, duration, rpe, withScore):
            var properties = info.properties
            properties["with_score"] = withScore
            if let duration { properties["duration_seconds"] = duration }
            if let rpe { properties["rpe"] = rpe }
            return properties
        case let .feedFilterChanged(filterTags, movementIds):
            return ["filter_tags": filterTags, "filter_movement_ids": movementIds]
        case let .movementExcluded(exerciseId, source), let .movementIncluded(exerciseId, source):
            return ["exercise_id": exerciseId, "source": source]
        case let .equipmentRemoved(equipmentId, source), let .equipmentRestored(equipmentId, source):
            return ["equipment_id": equipmentId, "source": source]
        }
        if let flow { properties["flow"] = flow }
        return properties
    }
}

/// Which metcon an event is about and where it was seen: the shared
/// properties of every `metcon_*` event. Tags are the catalog's own names.
struct MetconEventInfo: Equatable {
    let workoutId: Int
    let format: String?
    let tags: [String]
    /// "feed" or "saved".
    let source: String
    /// The card's place in the feed, from 0; nil outside the feed.
    var position: Int?
    /// The feed's filters when it was seen (tag names, "Has movement" ids);
    /// empty outside the feed.
    var filterTags: [String] = []
    var filterMovementIds: [Int] = []

    var properties: [String: AnyHashable] {
        var properties: [String: AnyHashable] = [
            "workout_id": workoutId,
            "tags": tags,
            "source": source,
            "filter_tags": filterTags,
            "filter_movement_ids": filterMovementIds,
        ]
        if let format { properties["format"] = format }
        if let position { properties["feed_position"] = position }
        return properties
    }
}

/// Where a MetconView was opened from, for its `metcon_*` events. A metcon
/// opened without one (a session block) sends none.
struct MetconAnalyticsContext {
    let source: String
    var position: Int?
    var filterTags: [String] = []
    var filterMovementIds: [Int] = []

    func info(for workout: HIITWorkoutItem) -> MetconEventInfo {
        MetconEventInfo(
            workoutId: workout.id,
            format: workout.format,
            tags: workout.tags.map(\.name),
            source: source,
            position: position,
            filterTags: filterTags,
            filterMovementIds: filterMovementIds
        )
    }
}
