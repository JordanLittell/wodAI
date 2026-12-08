//
//  MetconFeedViewModel.swift
//  wodAI
//
//  The Workout page: the reviewed catalog's metcons, one at a time, narrowed
//  by the filter bar (format, duration, body; see WorkoutFilters.swift).
//
//  The catalog comes in pages from `hiitWorkouts`, which sorts by id. So the
//  feed doesn't always open on the same oldest workouts, it learns the page
//  count from the first page, then visits every page in a shuffled order and
//  shuffles each page's workouts. No workout comes twice in one pass; once
//  every page is used the feed ends and offers to start over. Changing a
//  filter starts a new pass.
//
//  Filters: format and duration (tags, single-select; WorkoutFilters.swift)
//  and "Has movement": any number of movements, each one the workouts must
//  contain. The movement picker only offers movements found in the workouts
//  the other filters leave (`searchMovements`), so a pick never empties the
//  feed.
//
//  Apollo-free: the network is `MetconFeedAPI`, so tests and `-uiTesting`
//  run it on fixtures.
//

import Foundation

/// One page of the catalog.
struct MetconFeedPage: Equatable {
    let items: [HIITWorkoutItem]
    let totalPages: Int
}

/// A "Has movement" pick, or a picker row (`count`: matching workouts).
struct FeedMovement: Identifiable, Hashable {
    let id: Int
    let name: String
    var count: Int? = nil
}

/// What a request narrows the catalog by; everything is ANDed.
struct FeedFilter: Equatable {
    var tagIds: [Int] = []
    var exerciseIds: [Int] = []
}

struct MetconFeedAPI {
    /// A 1-based page of catalog workouts with every tag and movement in `filter`.
    var loadPage: (_ page: Int, _ limit: Int, _ filter: FeedFilter) async throws -> MetconFeedPage
    /// Backend tag name -> id, for the filter options' names.
    var loadTagCatalog: () async throws -> [String: Int]
    /// Tag name -> how many workouts it would leave, on top of `filter`.
    /// A name missing from the result leaves none.
    var tagCounts: (_ filter: FeedFilter) async -> [String: Int]
    /// Movements in the workouts `filter` leaves, most common first, without
    /// the ones already in it; `search` narrows by name.
    var searchMovements: (_ filter: FeedFilter, _ search: String) async throws -> [FeedMovement]
    /// The athlete's Skills exclusion: an excluded movement leaves the feed.
    var setMovementExcluded: (_ exerciseId: Int, _ excluded: Bool) async throws -> Void
}

@MainActor
final class MetconFeedViewModel: ObservableObject {
    enum Phase: Equatable {
        case loading
        case showing
        /// Nothing in the catalog matches the filters.
        case empty
        /// Every matching workout has been shown.
        case finished
        case failed(String)
    }

    /// The workouts loaded so far in this pass, in the order shown.
    @Published private(set) var items: [HIITWorkoutItem] = []
    /// The current card's place in `items`.
    @Published private(set) var index = 0
    @Published private(set) var phase: Phase = .loading
    @Published private(set) var filterSelection = FilterSelection()
    /// "Has movement" picks, in the order added.
    @Published private(set) var movements: [FeedMovement] = []
    /// Each dimension's selectable options; a dimension missing here has none
    /// and its menu is hidden. Options that would empty the feed are left out.
    @Published private(set) var filterOptions: [FilterDimension: [ResolvedFilterOption]] = [:]
    /// The movement just excluded from a movement page; drives the Undo toast.
    @Published private(set) var lastExcluded: FeedMovement?
    /// Set when Undo fails.
    @Published var exclusionError: String?

    static let pageSize = 25
    /// Load the next page when this few cards are left.
    static let prefetchThreshold = 3

    var current: HIITWorkoutItem? {
        guard phase == .showing, items.indices.contains(index) else { return nil }
        return items[index]
    }

    var hasFilters: Bool { !filterSelection.isEmpty || !movements.isEmpty }

    /// The current filters, as requests send them.
    var filter: FeedFilter {
        FeedFilter(tagIds: filterSelection.tagIds, exerciseIds: movements.map(\.id))
    }

    var canGoBack: Bool { phase == .showing ? index > 0 : !items.isEmpty }

    /// What the current card's events carry about where it was seen.
    var analyticsContext: MetconAnalyticsContext {
        MetconAnalyticsContext(source: "feed", position: index, filterTags: filterTagNames, filterMovementIds: movements.map(\.id))
    }

    private let api: MetconFeedAPI
    private let track: (AnalyticsEvent) -> Void
    private let shuffle: ([Int]) -> [Int]
    private let shuffleItems: ([HIITWorkoutItem]) -> [HIITWorkoutItem]
    private let now: () -> Date

    /// Pages of this pass not loaded yet, in the order they'll be used.
    private var pagesLeft: [Int] = []
    /// A page fetched before its turn (the first, which tells the count).
    private var stashed: [Int: [HIITWorkoutItem]] = [:]
    private var seenIds = Set<Int>()
    private var isLoadingPage = false
    /// Bumped by every new pass, so a page arriving for an old one is dropped.
    private var pass = 0
    private var tagIdsByName: [String: Int] = [:]
    private var cardShownAt: Date?

    init(
        api: MetconFeedAPI = .live,
        track: @escaping (AnalyticsEvent) -> Void = AnalyticsService.capture,
        shuffle: @escaping ([Int]) -> [Int] = { $0.shuffled() },
        shuffleItems: @escaping ([HIITWorkoutItem]) -> [HIITWorkoutItem] = { $0.shuffled() },
        now: @escaping () -> Date = Date.init
    ) {
        self.api = api
        self.track = track
        self.shuffle = shuffle
        self.shuffleItems = shuffleItems
        self.now = now
    }

    // MARK: - Loading

    /// First appearance: the tag catalog and the first pass. Safe to call on
    /// every appearance; it does nothing once the feed has started.
    func start() async {
        guard items.isEmpty, phase == .loading, pass == 0 else { return }
        async let catalog: Void = loadTagCatalog()
        await restart()
        await catalog
    }

    /// A new pass over the catalog with the current filters.
    func restart() async {
        pass += 1
        let thisPass = pass
        items = []
        index = 0
        seenIds = []
        stashed = [:]
        pagesLeft = []
        isLoadingPage = false
        cardShownAt = nil
        phase = .loading

        do {
            let first = try await api.loadPage(1, Self.pageSize, filter)
            guard thisPass == pass else { return }
            guard first.totalPages > 0, !first.items.isEmpty else {
                phase = .empty
                return
            }
            stashed[1] = first.items
            pagesLeft = shuffle(Array(1...first.totalPages))
            await loadNextPage()
            guard thisPass == pass else { return }
            // A shuffled page can come back empty if the catalog shrank
            // between calls; keep going until something shows or pages run out.
            while items.isEmpty, !pagesLeft.isEmpty {
                await loadNextPage()
                guard thisPass == pass else { return }
            }
            if items.isEmpty {
                phase = .empty
            } else {
                phase = .showing
                cardDidAppear()
            }
        } catch {
            guard thisPass == pass else { return }
            phase = .failed(Self.message(for: error))
        }
    }

    private func loadNextPage() async {
        guard !isLoadingPage, !pagesLeft.isEmpty else { return }
        isLoadingPage = true
        let thisPass = pass
        let page = pagesLeft.removeFirst()
        defer { if thisPass == pass { isLoadingPage = false } }

        let pageItems: [HIITWorkoutItem]
        if let cached = stashed.removeValue(forKey: page) {
            pageItems = cached
        } else {
            do {
                pageItems = try await api.loadPage(page, Self.pageSize, filter).items
            } catch {
                // Put it back for the next try; the cards already loaded stay.
                if thisPass == pass { pagesLeft.insert(page, at: 0) }
                return
            }
        }
        guard thisPass == pass else { return }
        let fresh = shuffleItems(pageItems).filter { seenIds.insert($0.id).inserted }
        items.append(contentsOf: fresh)
    }

    // MARK: - Moving through the feed

    func next() async {
        switch phase {
        case .showing:
            guard current != nil else { return }
            if index + 1 >= items.count { await loadNextPage() }
            if index + 1 < items.count {
                trackSkip()
                index += 1
                cardDidAppear()
                await prefetchIfNeeded()
            } else if pagesLeft.isEmpty {
                trackSkip()
                phase = .finished
                cardShownAt = nil
            }
        case .finished:
            await restart()
        default:
            return
        }
    }

    func previous() {
        switch phase {
        case .showing where index > 0:
            trackSkip()
            index -= 1
            cardDidAppear()
        case .finished where !items.isEmpty:
            index = items.count - 1
            phase = .showing
            cardDidAppear()
        default:
            return
        }
    }

    private func prefetchIfNeeded() async {
        if items.count - index <= Self.prefetchThreshold {
            await loadNextPage()
        }
    }

    // MARK: - Filters

    /// Selects (or clears, with nil) one dimension's value and starts a new pass.
    func setFilter(_ dimension: FilterDimension, to option: ResolvedFilterOption?) async {
        guard filterSelection[dimension] != option else { return }
        filterSelection[dimension] = option
        await filtersChanged()
    }

    /// Clears every filter, movements included.
    func clearFilters() async {
        guard hasFilters else { return }
        filterSelection.clear()
        movements = []
        await filtersChanged()
    }

    /// Adds a "Has movement" pick: workouts must contain it too.
    func addMovement(_ movement: FeedMovement) async {
        guard !movements.contains(where: { $0.id == movement.id }) else { return }
        movements.append(FeedMovement(id: movement.id, name: movement.name))
        await filtersChanged()
    }

    func removeMovement(_ movement: FeedMovement) async {
        guard movements.contains(where: { $0.id == movement.id }) else { return }
        movements.removeAll { $0.id == movement.id }
        await filtersChanged()
    }

    /// The picker's rows for `search`, given the other filters.
    func searchMovements(_ search: String) async throws -> [FeedMovement] {
        try await api.searchMovements(filter, search.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Excluding a movement

    /// Saves (or lifts) the athlete's exclusion of a movement; the movement
    /// page calls it and shows the error if it throws.
    func setMovementExcluded(_ exerciseId: Int, _ excluded: Bool) async throws {
        try await api.setMovementExcluded(exerciseId, excluded)
    }

    /// After an exclusion saves: every loaded workout with the movement leaves
    /// the feed, the current card included, so the next one shows. (Pages not
    /// loaded yet already leave it out server-side.) A "Has movement" pick of
    /// it would match nothing now, so it's dropped and the feed starts over.
    func movementExcluded(_ exerciseId: Int, name: String) async {
        track(.movementExcluded(exerciseId: exerciseId, source: "metcon_feed"))
        exclusionError = nil
        lastExcluded = FeedMovement(id: exerciseId, name: name)

        if movements.contains(where: { $0.id == exerciseId }) {
            movements.removeAll { $0.id == exerciseId }
            await filtersChanged()
            return
        }

        let contains = { (workout: HIITWorkoutItem) in workout.lines.contains { $0.exerciseId == exerciseId } }
        let keptBefore = items.prefix(index).filter { !contains($0) }.count
        items.removeAll(where: contains)
        stashed = stashed.mapValues { $0.filter { !contains($0) } }
        guard phase == .showing else { return }
        index = keptBefore

        while index >= items.count, !pagesLeft.isEmpty {
            await loadNextPage()
        }
        if index < items.count {
            cardDidAppear()
            await prefetchIfNeeded()
        } else if items.isEmpty {
            phase = .empty
            cardShownAt = nil
        } else {
            phase = .finished
            cardShownAt = nil
        }
        await refreshFilterOptions()
    }

    /// Lifts the exclusion just made. The cards it removed stay gone until
    /// the next pass.
    func undoExclude() async {
        guard let movement = lastExcluded else { return }
        lastExcluded = nil
        do {
            try await api.setMovementExcluded(movement.id, false)
            track(.movementIncluded(exerciseId: movement.id, source: "metcon_feed"))
        } catch {
            exclusionError = "Couldn't bring back \(movement.name). You can include it again from Skills."
        }
    }

    /// The toast timed out.
    func dismissExcludedToast() {
        lastExcluded = nil
    }

    private func filtersChanged() async {
        track(.feedFilterChanged(filterTags: filterTagNames, movementIds: movements.map(\.id)))
        async let options: Void = refreshFilterOptions()
        await restart()
        await options
    }

    private var filterTagNames: [String] {
        FilterDimension.allCases.compactMap { filterSelection[$0]?.option.tagName }
    }

    private func loadTagCatalog() async {
        guard tagIdsByName.isEmpty else { return }
        tagIdsByName = (try? await api.loadTagCatalog()) ?? [:]
        await refreshFilterOptions()
    }

    /// Which options each dimension can offer: each is counted against the
    /// other dimensions' selections only (counting it against its own would
    /// leave no sibling, since nothing is both AMRAP and EMOM). Counts are
    /// never shown; they only decide what to leave out. A dimension's own
    /// selection stays even at zero, so its chip keeps its label.
    func refreshFilterOptions() async {
        guard !tagIdsByName.isEmpty else { return }
        let catalog = tagIdsByName
        let selected = filterSelection
        let exerciseIds = movements.map(\.id)
        var resolved: [FilterDimension: [ResolvedFilterOption]] = [:]
        for dimension in FilterDimension.allCases {
            let counts = await api.tagCounts(FeedFilter(tagIds: selected.tagIds(excluding: dimension), exerciseIds: exerciseIds))
            let active = selected[dimension]?.option.tagName
            let options = dimension.options.compactMap { option -> ResolvedFilterOption? in
                guard let tagId = catalog[option.tagName] else { return nil }
                guard (counts[option.tagName] ?? 0) > 0 || option.tagName == active else { return nil }
                return ResolvedFilterOption(option: option, tagId: tagId)
            }
            if !options.isEmpty { resolved[dimension] = options }
        }
        // A newer change will redo this.
        guard selected == filterSelection, exerciseIds == movements.map(\.id) else { return }
        filterOptions = resolved
    }

    // MARK: - Analytics

    /// `metcon_viewed` is sent by the card itself (MetconView); the feed only
    /// times how long each card stays up.
    private func cardDidAppear() {
        cardShownAt = now()
    }

    /// The athlete moved on from the current card (call before moving).
    private func trackSkip() {
        guard let workout = current else { return }
        let seconds = cardShownAt.map { max(0, Int(now().timeIntervalSince($0).rounded())) } ?? 0
        track(.metconSkipped(analyticsContext.info(for: workout), secondsOnCard: seconds))
    }

    private static func message(for error: Error) -> String {
        if let error = error as? GraphQLCallError { return error.message }
        return "We couldn't load workouts. Check your connection and try again."
    }
}
