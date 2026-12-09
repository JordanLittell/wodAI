//
//  WorkoutFilters.swift
//  wodAI
//
//  The filter-bar model: two single-select dimensions. Format is the
//  workout's classified `metconFormat` (FeedFormat), not a tag: the old format
//  tags (amrap/emom/tabata/chipper/for-time) were only ever applied by a batch
//  script, so new workouts never got them. Duration is still backed by an
//  explicit allowlist of backend tag names. The feed's third filter, "Has
//  movement", isn't a tag either: see MetconFeedViewModel.
//
//  Body (full/upper/lower) was dropped in v1: it didn't help people choose.
//
//  Why an allowlist rather than "every tag in this category": the backend's tag
//  categories are shared by more than one vocabulary — `timeDomain` holds
//  short/medium/long alongside blast/grinder. Naming the options explicitly
//  keeps the dropdowns stable and readable no matter what else gets tagged
//  server-side.
//
//  Every dimension is single-select on purpose. The backend ANDs every filter,
//  so one value per dimension composes exactly right ("AMRAP _and_ short").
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

    /// The options, in display order. A tag option's name must match a backend `Tag.name`.
    var options: [FilterOption] {
        switch self {
        case .format:
            return FeedFormat.allCases.map { FilterOption(format: $0) }
        case .duration:
            return [
                FilterOption(tagName: "short", label: "Under 8 min", shortLabel: "<8 min"),
                FilterOption(tagName: "medium", label: "8–20 min"),
                FilterOption(tagName: "long", label: "Over 20 min", shortLabel: "20+ min"),
            ]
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

/// What an option filters on: a backend tag (by name; its numeric id is
/// resolved at runtime from the tag catalog, so the client never hard-codes
/// database ids) or a classified format.
enum FilterValue: Hashable {
    case tag(String)
    case format(FeedFormat)
}

/// One selectable value within a dimension.
struct FilterOption: Identifiable, Hashable {
    let value: FilterValue
    let label: String
    /// Abbreviated form for the chip, where all dimensions share an equal third
    /// of the row. `nil` when `label` is already short enough to fit.
    let shortLabel: String?

    init(tagName: String, label: String, shortLabel: String? = nil) {
        self.value = .tag(tagName)
        self.label = label
        self.shortLabel = shortLabel
    }

    init(format: FeedFormat) {
        self.value = .format(format)
        self.label = format.label
        self.shortLabel = format.shortLabel
    }

    /// The tag name, for a tag option.
    var tagName: String? {
        if case .tag(let name) = value { return name }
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
        case .tag(let name):      return name
        case .format(let format): return format.analyticsName
        }
    }

    /// What the chip shows. Menus always use the descriptive `label`, so the
    /// abbreviation never has to carry the explanation on its own.
    var chipLabel: String { shortLabel ?? label }
}

/// A resolved option, ready to render: the display option plus, for a tag
/// option, the backend tag id it resolves to (nil for a format, which goes on
/// the wire as itself). Options that would yield no workouts are dropped
/// upstream in `refreshFilterOptions`, so anything reaching the UI is selectable.
struct ResolvedFilterOption: Identifiable, Hashable {
    let option: FilterOption
    let tagId: Int?

    init(option: FilterOption, tagId: Int? = nil) {
        self.option = option
        self.tagId = tagId
    }

    var id: String { option.id }
    var label: String { option.label }
    var chipLabel: String { option.chipLabel }
}

/// The user's current filter state: at most one value per dimension.
struct FilterSelection: Equatable {
    private(set) var byDimension: [FilterDimension: ResolvedFilterOption] = [:]

    var isEmpty: Bool { byDimension.isEmpty }

    var activeCount: Int { byDimension.count }

    subscript(dimension: FilterDimension) -> ResolvedFilterOption? {
        get { byDimension[dimension] }
        set { byDimension[dimension] = newValue }
    }

    /// Every selected tag id — what goes on the wire as `tagIds`.
    var tagIds: [Int] {
        // Sorted so an unchanged selection always produces an identical array,
        // which keeps Equatable-driven refetches from firing spuriously.
        byDimension.values.compactMap(\.tagId).sorted()
    }

    /// The selected format — what goes on the wire as `metconFormat`.
    var format: FeedFormat? {
        byDimension.values.lazy.compactMap(\.option.format).first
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
