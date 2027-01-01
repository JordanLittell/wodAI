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
//  filter starts a new pass. One page loads at a time; anyone who needs the
//  next page while it's loading waits for that load. A page that fails to
//  load stops the feed with the error (Try again starts over) rather than
//  being retried in a loop. Excluding a movement, or taking a piece out of
//  the gym ("I don't have this"), shifts the server's page
//  numbers, so the feed re-reads the page count and queues every page again;
//  workouts already loaded are skipped by id.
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
    /// The Format menu's pick: workouts classified as this format.
    var format: FeedFormat? = nil
}

struct MetconFeedAPI {
    /// A 1-based page of catalog workouts with every tag and movement in `filter`, and its format.
    var loadPage: (_ page: Int, _ limit: Int, _ filter: FeedFilter) async throws -> MetconFeedPage
    /// Backend tag name -> id, for the filter options' names.
    var loadTagCatalog: () async throws -> [String: Int]
    /// Tag name -> how many workouts it would leave, on top of `filter`.
    /// A name missing from the result leaves none. Throws when the counts
    /// can't be read, which is not the same as none.
    var tagCounts: (_ filter: FeedFilter) async throws -> [String: Int]
    /// Format -> how many workouts it would leave, on top of `filter` (whose
    /// own format is ignored). A format missing from the result leaves none.
    /// Throws when the counts can't be read.
    var formatCounts: (_ filter: FeedFilter) async throws -> [FeedFormat: Int]
    /// Movements in the workouts `filter` leaves, most common first, without
    /// the ones already in it; `search` narrows by name.
    var searchMovements: (_ filter: FeedFilter, _ search: String) async throws -> [FeedMovement]
    /// The athlete's Skills exclusion: an excluded movement leaves the feed.
    var setMovementExcluded: (_ exerciseId: Int, _ excluded: Bool) async throws -> Void
    /// Takes a piece out of the athlete's active gym, or puts it back;
    /// workouts needing what the gym lacks leave the feed.
    var setEquipmentAvailable: (_ equipmentId: Int, _ available: Bool) async throws -> Void
}

@MainActor
final class MetconFeedViewModel: ObservableObject {
    /// The filter bar as a whole, so its menus appear together rather than
    /// one by one as their requests come back.
    enum FilterBarState: Equatable {
        /// The tag catalog and the menus' options are on their way: the bar
        /// shows every control as a placeholder.
        case loading
        case ready
        /// The tag catalog or the menus' counts couldn't be read; Format and
        /// Duration can't be offered until a retry (`retryFilters`, or the
        /// feed restarting).
        case unavailable
    }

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
    @Published private(set) var filterBarState: FilterBarState = .loading
    /// The movement just excluded from a movement page; drives the Undo toast.
    @Published private(set) var lastExcluded: FeedMovement?
    /// The piece just taken out of the gym; drives its Undo toast.
    @Published private(set) var lastRemovedEquipment: RequiredEquipment?
    /// Set when Undo, or saving a missing piece, fails.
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
        FeedFilter(tagIds: filterSelection.tagIds, exerciseIds: movements.map(\.id), format: filterSelection.format)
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
    /// The page being loaded, if any; it finishes with its error, or nil.
    private var pageLoad: Task<Error?, Never>?
    /// A `next()` is waiting on a page; further taps are ignored until it's done.
    private var isAdvancing = false
    /// Bumped by every new pass, and when an exclusion renumbers the pages,
    /// so a page requested under the old numbering is dropped.
    private var pass = 0
    private var tagIdsByName: [String: Int] = [:]
    /// Whether the tag catalog has been read (it may be empty).
    private var tagCatalogLoaded = false
    private var isLoadingTagCatalog = false
    private var cardShownAt: Date?
    /// A removal or its Undo is being saved. One at a time, so `removal` is
    /// always the one the Undo on its way belongs to.
    private var isSavingEquipment = false
    /// What the last equipment removal took out of this pass, for its Undo;
    /// nil once a new pass starts.
    private var removal: EquipmentRemoval?

    private struct EquipmentRemoval {
        /// Every workout taken out, so Undo can let them come round again.
        let droppedIds: Set<Int>
        /// The card that was showing, if it was one of them.
        let card: HIITWorkoutItem?
    }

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
    /// every appearance; once the feed has started it only retries filters
    /// that failed to load.
    func start() async {
        guard items.isEmpty, phase == .loading, pass == 0 else {
            await loadTagCatalog()
            return
        }
        await restart()
    }

    /// A new pass over the catalog with the current filters. Filters that
    /// failed to load are tried again alongside it (Try again, Start over).
    func restart() async {
        async let filters: Void = loadTagCatalog()
        await startPass()
        await filters
    }

    /// Tries the filter bar's tag catalog again (its Retry chip).
    func retryFilters() async {
        await loadTagCatalog()
    }

    private func startPass() async {
        pass += 1
        let thisPass = pass
        items = []
        index = 0
        seenIds = []
        stashed = [:]
        pagesLeft = []
        pageLoad = nil
        isAdvancing = false
        cardShownAt = nil
        removal = nil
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
            // A shuffled page can come back empty if the catalog shrank
            // between calls; keep going until something shows or pages run
            // out. A failed page stops here: Try again starts over.
            while items.isEmpty, !pagesLeft.isEmpty {
                let error = await loadNextPage()
                guard thisPass == pass else { return }
                if let error { throw error }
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

    /// Loads the next page of the queue, or waits for the one already loading.
    /// Returns the error if that page failed; it goes back on the queue, and
    /// the caller decides whether to stop. Callers check `pass` afterwards.
    @discardableResult
    private func loadNextPage() async -> Error? {
        if let pageLoad { return await pageLoad.value }
        guard !pagesLeft.isEmpty else { return nil }
        let thisPass = pass
        let page = pagesLeft.removeFirst()
        let load = Task { () -> Error? in
            defer { if thisPass == self.pass { self.pageLoad = nil } }
            let pageItems: [HIITWorkoutItem]
            if let cached = self.stashed.removeValue(forKey: page) {
                pageItems = cached
            } else {
                do {
                    pageItems = try await self.api.loadPage(page, Self.pageSize, self.filter).items
                } catch {
                    // Back on the queue for a retry; the cards already loaded stay.
                    if thisPass == self.pass { self.pagesLeft.insert(page, at: 0) }
                    return error
                }
            }
            guard thisPass == self.pass else { return nil }
            let fresh = self.shuffleItems(pageItems).filter { self.seenIds.insert($0.id).inserted }
            self.items.append(contentsOf: fresh)
            return nil
        }
        pageLoad = load
        return await load.value
    }

    // MARK: - Moving through the feed

    func next() async {
        switch phase {
        case .showing:
            guard current != nil, !isAdvancing else { return }
            if index + 1 >= items.count {
                // Wait for the next page, the one already loading included,
                // so the feed never ends while cards are on their way.
                let thisPass = pass
                isAdvancing = true
                var error: Error?
                // Keep waiting while more is on its way: a load in flight, or
                // the queue an exclusion has just rebuilt.
                repeat {
                    error = await loadNextPage()
                    // A new pass (filters, an exclusion) resets isAdvancing itself
                    // and must not be advanced by this older tap.
                    guard thisPass == pass else { return }
                } while error == nil && index + 1 >= items.count && (pageLoad != nil || !pagesLeft.isEmpty)
                isAdvancing = false
                guard phase == .showing else { return }
                // Offline: stay on this card; the next tap tries again.
                if error != nil, index + 1 >= items.count { return }
            }
            if index + 1 < items.count {
                trackSkip()
                index += 1
                cardDidAppear()
                await prefetchIfNeeded()
            } else if pagesLeft.isEmpty, pageLoad == nil {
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
        lastRemovedEquipment = nil
        removal = nil
        lastExcluded = FeedMovement(id: exerciseId, name: name)

        if movements.contains(where: { $0.id == exerciseId }) {
            movements.removeAll { $0.id == exerciseId }
            await filtersChanged()
            return
        }

        await dropWorkouts { workout in workout.lines.contains { $0.exerciseId == exerciseId } }
    }

    /// Takes every loaded workout that `leaves` out of the feed, the current
    /// card included, once the server leaves them out too.
    private func dropWorkouts(where leaves: (HIITWorkoutItem) -> Bool) async {
        // Still opening: start over, so every page is read without them.
        if phase == .loading {
            await restart()
            await refreshFilterOptions()
            return
        }

        let keptBefore = items.prefix(index).filter { !leaves($0) }.count
        items.removeAll(where: leaves)
        stashed = stashed.mapValues { $0.filter { !leaves($0) } }
        guard phase == .showing else { return }
        index = keptBefore

        let thisPass = await renumberPages()
        // A filter change during the read started its own pass: leave it be.
        guard thisPass == pass else { return }
        var failure: Error?
        while index >= items.count, !pagesLeft.isEmpty {
            failure = await loadNextPage()
            guard thisPass == pass else { return }
            if failure != nil { break }
        }
        if index < items.count {
            cardDidAppear()
            await prefetchIfNeeded()
        } else if let failure {
            // Out of loaded cards and the next page won't come: say so.
            phase = .failed(Self.message(for: failure))
            cardShownAt = nil
        } else if items.isEmpty {
            phase = .empty
            cardShownAt = nil
        } else {
            phase = .finished
            cardShownAt = nil
        }
        await refreshFilterOptions()
    }

    /// After an exclusion (or a change to the gym) the server's pages change, so its
    /// page numbers shift and workouts move onto pages already used. Re-read
    /// the page count and queue every page again; workouts already loaded
    /// are skipped by id. If page 1 can't be read, the old queue stays (some
    /// workouts may be missed this pass, but the feed goes on). Returns the
    /// pass the new queue belongs to. The read stands as the page load in
    /// flight, so a Next tap meanwhile waits for the new queue rather than
    /// finding none and ending the feed.
    private func renumberPages() async -> Int {
        pass += 1
        let thisPass = pass
        let oldQueue = pagesLeft
        let oldStash = stashed
        isAdvancing = false
        pagesLeft = []
        stashed = [:]
        let reading = Task { () -> Error? in
            defer { if thisPass == self.pass { self.pageLoad = nil } }
            do {
                let first = try await self.api.loadPage(1, Self.pageSize, self.filter)
                guard thisPass == self.pass else { return nil }
                self.stashed[1] = first.items
                self.pagesLeft = first.totalPages > 0 ? self.shuffle(Array(1...first.totalPages)) : []
            } catch {
                guard thisPass == self.pass else { return nil }
                self.pagesLeft = oldQueue
                self.stashed = oldStash
            }
            return nil
        }
        pageLoad = reading
        _ = await reading.value
        return thisPass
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

    // MARK: - Equipment the athlete doesn't have

    /// "I don't have this": takes the piece out of the active gym (the server
    /// makes one, "My gym", when none is active), and every workout that needs
    /// it out of the feed. Nothing changes if it can't be saved.
    func removeEquipment(_ equipment: RequiredEquipment) async {
        guard !isSavingEquipment else { return }
        isSavingEquipment = true
        exclusionError = nil
        do {
            try await api.setEquipmentAvailable(equipment.id, false)
        } catch {
            isSavingEquipment = false
            exclusionError = "Couldn't take \(equipment.name) out of your gym. Check your connection and try again."
            return
        }
        isSavingEquipment = false
        track(.equipmentRemoved(equipmentId: equipment.id, source: "metcon_feed"))

        let needsIt = { (workout: HIITWorkoutItem) in workout.requiredEquipment.contains { $0.id == equipment.id } }
        lastExcluded = nil
        lastRemovedEquipment = equipment
        removal = EquipmentRemoval(
            droppedIds: Set(items.filter(needsIt).map(\.id)),
            card: current.flatMap { needsIt($0) ? $0 : nil }
        )
        await dropWorkouts(where: needsIt)
    }

    /// Puts the piece back in the gym and returns to the card it took away.
    /// The other workouts it took come round again later in the pass.
    func undoRemoveEquipment() async {
        guard let equipment = lastRemovedEquipment, !isSavingEquipment else { return }
        lastRemovedEquipment = nil
        isSavingEquipment = true
        do {
            try await api.setEquipmentAvailable(equipment.id, true)
            isSavingEquipment = false
        } catch {
            isSavingEquipment = false
            exclusionError = "Couldn't put back \(equipment.name). You can add it again from Equipment."
            return
        }
        track(.equipmentRestored(equipmentId: equipment.id, source: "metcon_feed"))

        // A pass started since (a filter change) was read without the piece.
        guard let removal else {
            async let options: Void = refreshFilterOptions()
            await restart()
            await options
            return
        }
        self.removal = nil
        seenIds.subtract(removal.droppedIds)
        if let card = removal.card {
            seenIds.insert(card.id)
            index = min(index, items.count)
            items.insert(card, at: index)
            phase = .showing
            cardDidAppear()
        }
        let thisPass = await renumberPages()
        guard thisPass == pass else { return }
        if phase == .showing { await prefetchIfNeeded() }
        await refreshFilterOptions()
    }

    /// The toast timed out.
    func dismissEquipmentToast() {
        lastRemovedEquipment = nil
    }

    private func filtersChanged() async {
        track(.feedFilterChanged(filterTags: filterTagNames, movementIds: movements.map(\.id)))
        async let options: Void = refreshFilterOptions()
        await restart()
        await options
    }

    /// What analytics sends as the filters: each selected option's name (a
    /// format sends its old tag's name, so events stay comparable).
    private var filterTagNames: [String] {
        FilterDimension.allCases.compactMap { filterSelection[$0]?.option.id }
    }

    /// Reads the tag catalog once; does nothing when it's loaded or loading.
    /// The bar shows placeholders until the menus' options are resolved too.
    /// Only Duration needs it; Format is resolved without tags.
    private func loadTagCatalog() async {
        guard !isLoadingTagCatalog else { return }
        if tagCatalogLoaded {
            // The catalog is in, but the menus' counts failed: try those again.
            if filterBarState == .unavailable { await refreshFilterOptions() }
            return
        }
        isLoadingTagCatalog = true
        defer { isLoadingTagCatalog = false }
        filterBarState = .loading
        do {
            tagIdsByName = try await api.loadTagCatalog()
            tagCatalogLoaded = true
        } catch {
            filterBarState = .unavailable
            return
        }
        await refreshFilterOptions()
    }

    /// Which options each dimension can offer: each is counted against the
    /// other dimensions' selections only (counting it against its own would
    /// leave no sibling, since nothing is both AMRAP and EMOM). Counts are
    /// never shown; they only decide what to leave out. A dimension's own
    /// selection stays even at zero, so its chip keeps its label.
    func refreshFilterOptions() async {
        guard tagCatalogLoaded else { return }
        let catalog = tagIdsByName
        let selected = filterSelection
        let exerciseIds = movements.map(\.id)
        var resolved: [FilterDimension: [ResolvedFilterOption]] = [:]
        for dimension in FilterDimension.allCases {
            let others = selected.excluding(dimension)
            let context = FeedFilter(tagIds: others.tagIds, exerciseIds: exerciseIds, format: others.format)
            let active = selected[dimension]?.option
            let options: [ResolvedFilterOption]
            switch dimension {
            case .format:
                guard let counts = try? await api.formatCounts(context) else { return optionsFailed(selected, exerciseIds) }
                options = dimension.options.compactMap { option in
                    guard let format = option.format else { return nil }
                    guard (counts[format] ?? 0) > 0 || option == active else { return nil }
                    return ResolvedFilterOption(option: option)
                }
            case .duration:
                guard let counts = try? await api.tagCounts(context) else { return optionsFailed(selected, exerciseIds) }
                options = dimension.options.compactMap { option in
                    guard let name = option.tagName, let tagId = catalog[name] else { return nil }
                    guard (counts[name] ?? 0) > 0 || option == active else { return nil }
                    return ResolvedFilterOption(option: option, tagId: tagId)
                }
            }
            if !options.isEmpty { resolved[dimension] = options }
        }
        // A newer change will redo this.
        guard selected == filterSelection, exerciseIds == movements.map(\.id) else { return }
        filterOptions = resolved
        filterBarState = .ready
    }

    /// A menu's counts couldn't be read: rather than hide the menu as if
    /// nothing matched, the bar offers Retry (`retryFilters`, or the feed
    /// starting over), unless a newer change is already redoing this.
    private func optionsFailed(_ selected: FilterSelection, _ exerciseIds: [Int]) {
        guard selected == filterSelection, exerciseIds == movements.map(\.id) else { return }
        filterOptions = [:]
        filterBarState = .unavailable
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
