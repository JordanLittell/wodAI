//
//  WorkoutFilters.swift
//  wodAI
//
//  The filter-bar model: two single-select dimensions, neither of them a tag.
//  Format is the workout's classified `metconFormat` (FeedFormat). Duration is
//  a range of workout length, read from the workout's clock by the server,
//  which also decides the bands and their labels (FeedDuration). The feed's
//  third filter, "Has movement", is in MetconFeedViewModel.
//
//  Body (full/upper/lower) was dropped in v1: it didn't help people choose.
//
//  Every dimension is single-select on purpose. The backend ANDs every filter,
//  so one value per dimension composes exactly right ("AMRAP _and_ 5–15 min").
//
//  There is deliberately no intensity dimension. Intensity is a mode of
//  execution rather than a property of the workout — the same piece is a burner
//  or a warm-up depending on how it is attacked — and a single workout can carry
//  several stimuli at once, which a single-select dropdown cannot express.

import Foundation

/// One dropdown in the filter bar.
enum FilterDimension: String, CaseIterable, Identifiable, Hashable {
    case format
    case duration

    var id: String { rawValue }

    /// Label shown when nothing is selected, and as the menu's header.
    var title: String {
        switch self {
        case .format:    return "Format"
        case .duration:  return "Duration"
        }
    }

    var icon: String {
        switch self {
        case .format:    return "square.grid.2x2"
        case .duration:  return "clock"
        }
    }
}

/// The Format menu's values: the backend's `MetconFormat`, which the server
/// classifies onto each workout. Raw values are the GraphQL enum values; the
/// order is the menu's.
enum FeedFormat: String, CaseIterable, Hashable {
    case forTime = "FOR_TIME"
    case amrap = "AMRAP"
    case emom = "EMOM"
    case tabata = "TABATA"
    case forLoad = "FOR_LOAD"
    case forReps = "FOR_REPS"
    case timedIntervals = "TIMED_INTERVALS"

    var label: String {
        switch self {
        case .forTime:        return "For Time"
        case .amrap:          return "AMRAP"
        case .emom:           return "EMOM"
        case .tabata:         return "Tabata"
        case .forLoad:        return "For Load"
        case .forReps:        return "For Reps"
        case .timedIntervals: return "Timed Intervals"
        }
    }

    /// Shorter form for the chip, where the dimensions share the row.
    var shortLabel: String? {
        self == .timedIntervals ? "Intervals" : nil
    }

    /// The name analytics sends: the old format tag's name where there was
    /// one ("for-time", "amrap", "emom", "tabata"), so the events stay
    /// comparable across the switch.
    var analyticsName: String {
        rawValue.lowercased().replacingOccurrences(of: "_", with: "-")
    }
}

/// One band of the Duration menu, as the server gave it: from `minSeconds` up
/// to, but not including, `belowSeconds` (nil is open-ended).
struct FeedDuration: Hashable {
    /// Stable; what analytics sends.
    let key: String
    let label: String
    let minSeconds: Int?
    let belowSeconds: Int?
}

/// What an option filters on.
enum FilterValue: Hashable {
    case duration(FeedDuration)
    case format(FeedFormat)
}

/// One selectable value within a dimension. Options that would yield no
/// workouts are dropped upstream in `refreshFilterOptions`, so anything
/// reaching the UI is selectable.
struct FilterOption: Identifiable, Hashable {
    let value: FilterValue
    let label: String
    /// Abbreviated form for the chip, where the dimensions share the row.
    /// `nil` when `label` is already short enough to fit.
    let shortLabel: String?

    init(duration: FeedDuration) {
        self.value = .duration(duration)
        self.label = duration.label
        self.shortLabel = nil
    }

    init(format: FeedFormat) {
        self.value = .format(format)
        self.label = format.label
        self.shortLabel = format.shortLabel
    }

    /// The length band, for a duration option.
    var duration: FeedDuration? {
        if case .duration(let duration) = value { return duration }
        return nil
    }

    /// The format, for a format option.
    var format: FeedFormat? {
        if case .format(let format) = value { return format }
        return nil
    }

    /// Stable across launches; also the name analytics sends.
    var id: String {
        switch value {
        case .duration(let duration): return duration.key
        case .format(let format):     return format.analyticsName
        }
    }

    /// What the chip shows. Menus always use the descriptive `label`, so the
    /// abbreviation never has to carry the explanation on its own.
    var chipLabel: String { shortLabel ?? label }
}

/// The user's current filter state: at most one value per dimension.
struct FilterSelection: Equatable {
    private(set) var byDimension: [FilterDimension: FilterOption] = [:]

    var isEmpty: Bool { byDimension.isEmpty }

    var activeCount: Int { byDimension.count }

    subscript(dimension: FilterDimension) -> FilterOption? {
        get { byDimension[dimension] }
        set { byDimension[dimension] = newValue }
    }

    /// The selected length band — what goes on the wire as `duration`.
    var duration: FeedDuration? {
        byDimension.values.lazy.compactMap(\.duration).first
    }

    /// The selected format — what goes on the wire as `metconFormat`.
    var format: FeedFormat? {
        byDimension.values.lazy.compactMap(\.format).first
    }

    /// The selection *without* one dimension — the context for counting that
    /// dimension's own options. Without this, an already-selected value would
    /// zero out its siblings (nothing is both AMRAP and EMOM), making it look
    /// like you can never switch formats.
    func excluding(_ dimension: FilterDimension) -> FilterSelection {
        var copy = self
        copy.byDimension[dimension] = nil
        return copy
    }

    mutating func clear() {
        byDimension.removeAll()
    }
}
