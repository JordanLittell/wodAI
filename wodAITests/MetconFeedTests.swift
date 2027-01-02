//
//  MetconFeedTests.swift
//  wodAITests
//
//  The Workout page's metcon feed: paging through the catalog in a shuffled
//  order without repeats, filters, the end of a pass, and its events.
//

import Foundation
import Testing
@testable import wodAI

/// A fake catalog of `count` workouts, `pageSize` per page, recording calls.
/// The fake catalog's Duration menu. Even workouts are 4 minutes, odd ones 10.
private let under5 = FeedDuration(key: "under-5-min", label: "Under 5 min", minSeconds: nil, belowSeconds: 300)
private let fiveTo15 = FeedDuration(key: "5-15-min", label: "5–15 min", minSeconds: 300, belowSeconds: 900)

@MainActor
private final class FakeCatalog {
    var workouts: [HIITWorkoutItem]
    var pageCalls: [(page: Int, filter: FeedFilter)] = []
    /// Movements per workout id: every workout has 100; even ones also 200.
    func movementIds(_ id: Int) -> [Int] { id.isMultiple(of: 2) ? [100, 200] : [100] }
    var failPages = Set<Int>()
    /// Excluded movement ids; pages leave their workouts out, like the server.
    var excluded = Set<Int>()
    var exclusionCalls: [(id: Int, excluded: Bool)] = []
    var failExclusion = false
    /// Equipment ids the gym lacks; pages leave out workouts needing one.
    var missing = Set<Int>()
    var equipmentCalls: [(id: Int, available: Bool)] = []
    var failEquipment = false
    let pageSize: Int

    init(count: Int, pageSize: Int = MetconFeedViewModel.pageSize, format: (Int) -> FeedFormat = { $0.isMultiple(of: 2) ? .amrap : .emom }) {
        self.pageSize = pageSize
        workouts = (1...max(count, 1)).prefix(count).map { n in
            HIITWorkoutItem(
                id: n, format: nil, displayText: "W\(n)", stimulus: "", constraintType: "time",
                constraintMagnitude: 600, timeCap: nil, timingScheme: nil,
                tags: [],
                lines: (n.isMultiple(of: 2) ? [100, 200] : [100]).enumerated().map { line, exerciseId in
                    HIITLine(line: line, partId: nil, exerciseId: exerciseId, name: "M\(exerciseId)", patterns: "",
                             amount: 10, amountUnit: "reps", max: false, load: nil, loadUnit: nil)
                },
                metconFormat: format(n),
                // Everyone needs 1 (Kettlebells); even ones also 2 (Rower).
                requiredEquipment: Self.equipment(n)
            )
        }
    }

    static func equipment(_ id: Int) -> [RequiredEquipment] {
        let kettlebells = RequiredEquipment(id: 1, name: "Kettlebells")
        return id.isMultiple(of: 2) ? [kettlebells, RequiredEquipment(id: 2, name: "Rower")] : [kettlebells]
    }

    var api: MetconFeedAPI {
        MetconFeedAPI(
            loadPage: { [unowned self] page, _, filter in
                pageCalls.append((page, filter))
                if failPages.contains(page) { throw GraphQLCallError(message: "down", code: nil) }
                let matching = workouts.filter { w in
                    (filter.duration == nil || filter.duration == (w.id.isMultiple(of: 2) ? under5 : fiveTo15))
                        && (filter.format == nil || w.metconFormat == filter.format)
                        && filter.exerciseIds.allSatisfy { movementIds(w.id).contains($0) }
                        && excluded.isDisjoint(with: movementIds(w.id))
                        && missing.isDisjoint(with: w.requiredEquipment.map(\.id))
                }
                let pages = Int((Double(matching.count) / Double(pageSize)).rounded(.up))
                let start = (page - 1) * pageSize
                let slice = start < matching.count ? Array(matching[start..<min(start + pageSize, matching.count)]) : []
                return MetconFeedPage(items: slice, totalPages: pages)
            },
            durations: { _ in [under5, fiveTo15] },
            // For Time and the rest leave none.
            formatCounts: { _ in [.amrap: 5, .emom: 5] },
            searchMovements: { filter, search in
                [FeedMovement(id: 100, name: "Burpees", count: 9), FeedMovement(id: 200, name: "Thrusters", count: 4)]
                    .filter { !filter.exerciseIds.contains($0.id) }
                    .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            },
            setMovementExcluded: { [unowned self] id, isExcluded in
                if failExclusion { throw GraphQLCallError(message: "down", code: nil) }
                exclusionCalls.append((id, isExcluded))
                if isExcluded { excluded.insert(id) } else { excluded.remove(id) }
            },
            setEquipmentAvailable: { [unowned self] id, available in
                if failEquipment { throw GraphQLCallError(message: "down", code: nil) }
                equipmentCalls.append((id, available))
                if available { missing.remove(id) } else { missing.insert(id) }
            }
        )
    }
}

/// Holds one page's response until `open()`, so a test can act while it's loading.
@MainActor
private final class PageGate {
    let page: Int
    private(set) var waiting = false
    private var release: CheckedContinuation<Void, Never>?
    private var used = false

    init(page: Int) { self.page = page }

    func api(_ base: MetconFeedAPI) -> MetconFeedAPI {
        var api = base
        api.loadPage = { [unowned self] page, limit, filter in
            if page == self.page, !self.used {
                self.used = true
                self.waiting = true
                await withCheckedContinuation { self.release = $0 }
            }
            return try await base.loadPage(page, limit, filter)
        }
        return api
    }

    func open() {
        release?.resume()
        release = nil
    }
}

/// Lets other main-actor tasks run until `condition` holds.
@MainActor
private func settle(until condition: () -> Bool) async {
    for _ in 0..<1000 where !condition() { await Task.yield() }
}

@MainActor
struct MetconFeedTests {
    /// Pages in a fixed order and no shuffling within a page, so tests read plainly.
    private func feed(_ catalog: FakeCatalog, pageOrder: [Int]? = nil, track: @escaping (AnalyticsEvent) -> Void = { _ in }, now: @escaping () -> Date = Date.init) -> MetconFeedViewModel {
        MetconFeedViewModel(
            api: catalog.api,
            track: track,
            shuffle: { pages in pageOrder ?? pages },
            shuffleItems: { $0 },
            now: now
        )
    }

    @Test func opensOnTheFirstShuffledPage() async {
        let catalog = FakeCatalog(count: 60)
        let model = feed(catalog, pageOrder: [3, 1, 2])
        await model.start()
        #expect(model.phase == .showing)
        #expect(model.current?.id == 51)
        // Page 1 is fetched once to learn the count, then page 3 for its turn.
        #expect(catalog.pageCalls.map(\.page) == [1, 3])
    }

    @Test func cyclesEveryWorkoutOnceThenFinishes() async {
        let catalog = FakeCatalog(count: 30)
        let model = feed(catalog)
        await model.start()
        var seen = [model.current!.id]
        while model.phase == .showing {
            await model.next()
            if let id = model.current?.id { seen.append(id) }
        }
        #expect(model.phase == .finished)
        #expect(seen == Array(1...30))
        // Page 1 came from the stash, never fetched twice.
        #expect(catalog.pageCalls.map(\.page) == [1, 2])
    }

    @Test func previousGoesBackAndReturnsFromTheEnd() async {
        let catalog = FakeCatalog(count: 2)
        let model = feed(catalog)
        await model.start()
        await model.next()
        #expect(model.current?.id == 2)
        model.previous()
        #expect(model.current?.id == 1)
        await model.next()
        await model.next()
        #expect(model.phase == .finished)
        model.previous()
        #expect(model.current?.id == 2)
    }

    @Test func nextAtTheEndStartsANewPass() async {
        let catalog = FakeCatalog(count: 1)
        let model = feed(catalog)
        await model.start()
        await model.next()
        #expect(model.phase == .finished)
        await model.next()
        #expect(model.phase == .showing)
        #expect(model.current?.id == 1)
    }

    @Test func aFormatFilterRestartsWithTheFormat() async {
        let catalog = FakeCatalog(count: 10)
        var events: [AnalyticsEvent] = []
        let model = feed(catalog, track: { events.append($0) })
        await model.start()
        let amrap = FilterOption(format: .amrap)
        await model.setFilter(.format, to: amrap)
        #expect(catalog.pageCalls.last?.filter.format == .amrap)
        #expect(catalog.pageCalls.last?.filter.duration == nil)
        #expect(model.current?.id == 2)
        #expect(model.index == 0)
        #expect(events.contains(.feedFilterChanged(filterTags: ["amrap"], movementIds: [])))
        #expect(model.analyticsContext.filterTags == ["amrap"])
    }

    @Test func formatAndDurationCombine() async {
        let catalog = FakeCatalog(count: 10)
        let model = feed(catalog)
        await model.start()
        await model.setFilter(.format, to: FilterOption(format: .amrap))
        await model.setFilter(.duration, to: FilterOption(duration: under5))
        #expect(catalog.pageCalls.last?.filter == FeedFilter(exerciseIds: [], format: .amrap, duration: under5))
        #expect(model.analyticsContext.filterTags == ["amrap", "under-5-min"])
    }

    @Test func movementsAreANDedAndRemovable() async {
        let catalog = FakeCatalog(count: 6)
        var events: [AnalyticsEvent] = []
        let model = feed(catalog, track: { events.append($0) })
        await model.start()

        let offered = try? await model.searchMovements("")
        #expect(offered?.map(\.id) == [100, 200])

        await model.addMovement(FeedMovement(id: 100, name: "Burpees"))
        await model.addMovement(FeedMovement(id: 200, name: "Thrusters", count: 4))
        #expect(model.movements.map(\.name) == ["Burpees", "Thrusters"])
        #expect(model.movements.allSatisfy { $0.count == nil })
        #expect(catalog.pageCalls.last?.filter.exerciseIds == [100, 200])
        #expect(model.current?.id == 2)
        #expect(events.last == .feedFilterChanged(filterTags: [], movementIds: [100, 200]))
        #expect(model.analyticsContext.filterMovementIds == [100, 200])
        // Picked ones aren't offered again.
        #expect((try? await model.searchMovements(""))?.isEmpty == true)

        // Adding a pick twice changes nothing.
        let calls = catalog.pageCalls.count
        await model.addMovement(FeedMovement(id: 100, name: "Burpees"))
        #expect(catalog.pageCalls.count == calls)

        await model.removeMovement(FeedMovement(id: 200, name: "Thrusters"))
        #expect(model.movements.map(\.id) == [100])
        #expect(catalog.pageCalls.last?.filter.exerciseIds == [100])
        #expect(model.current?.id == 1)

        await model.clearFilters()
        #expect(model.movements.isEmpty)
        #expect(!model.hasFilters)
    }

    @Test func excludingAMovementDropsItsWorkoutsAndShowsTheNext() async {
        let catalog = FakeCatalog(count: 6)
        var events: [AnalyticsEvent] = []
        let model = feed(catalog, track: { events.append($0) })
        await model.start()
        await model.next()
        await model.next()
        #expect(model.current?.id == 3)
        try? await model.setMovementExcluded(200, true)
        await model.movementExcluded(200, name: "Thrusters")
        // 2, 4 and 6 have Thrusters: 1 stays behind, 3 (no Thrusters) stays current.
        #expect(model.items.map(\.id) == [1, 3, 5])
        #expect(model.current?.id == 3)
        #expect(model.lastExcluded == FeedMovement(id: 200, name: "Thrusters"))
        #expect(events.contains(.movementExcluded(exerciseId: 200, source: "metcon_feed")))
    }

    @Test func excludingTheCurrentCardsMovementMovesToTheNext() async {
        let catalog = FakeCatalog(count: 6)
        let model = feed(catalog)
        await model.start()
        await model.next()
        #expect(model.current?.id == 2)
        await model.movementExcluded(200, name: "Thrusters")
        #expect(model.current?.id == 3)
        #expect(model.index == 1)
    }

    @Test func excludingWhatEveryWorkoutHasEmptiesTheFeed() async {
        let catalog = FakeCatalog(count: 3)
        let model = feed(catalog)
        await model.start()
        await model.movementExcluded(100, name: "Burpees")
        #expect(model.phase == .empty)
    }

    @Test func excludingAPickedMovementDropsThePickAndStartsOver() async {
        let catalog = FakeCatalog(count: 6)
        let model = feed(catalog)
        await model.start()
        await model.addMovement(FeedMovement(id: 200, name: "Thrusters"))
        try? await model.setMovementExcluded(200, true)
        await model.movementExcluded(200, name: "Thrusters")
        #expect(model.movements.isEmpty)
        #expect(catalog.pageCalls.last?.filter.exerciseIds == [])
        #expect(model.items.map(\.id) == [1, 3, 5])
    }

    @Test func undoLiftsTheExclusion() async {
        let catalog = FakeCatalog(count: 4)
        let model = feed(catalog)
        await model.start()
        try? await model.setMovementExcluded(200, true)
        await model.movementExcluded(200, name: "Thrusters")
        await model.undoExclude()
        #expect(catalog.exclusionCalls.map(\.excluded) == [true, false])
        #expect(catalog.excluded.isEmpty)
        #expect(model.lastExcluded == nil)
        #expect(model.exclusionError == nil)
    }

    @Test func aFailedUndoSaysSo() async {
        let catalog = FakeCatalog(count: 4)
        let model = feed(catalog)
        await model.start()
        await model.movementExcluded(200, name: "Thrusters")
        catalog.failExclusion = true
        await model.undoExclude()
        #expect(model.exclusionError != nil)
    }

    @Test func noMatchesIsEmpty() async {
        let catalog = FakeCatalog(count: 4, format: { _ in .emom })
        let model = feed(catalog)
        await model.start()
        let forTime = FilterOption(format: .forTime)
        await model.setFilter(.format, to: forTime)
        #expect(model.phase == .empty)
        await model.clearFilters()
        #expect(model.phase == .showing)
    }

    @Test func aFailedFirstPageShowsTheError() async {
        let catalog = FakeCatalog(count: 4)
        catalog.failPages = [1]
        let model = feed(catalog)
        await model.start()
        #expect(model.phase == .failed("down"))
        catalog.failPages = []
        await model.restart()
        #expect(model.phase == .showing)
    }

    @Test func aFailedShuffledPageStopsInsteadOfRetrying() async {
        let catalog = FakeCatalog(count: 60)
        catalog.failPages = [3]
        let model = feed(catalog, pageOrder: [3, 1, 2])
        await model.start()
        #expect(model.phase == .failed("down"))
        #expect(catalog.pageCalls.map(\.page) == [1, 3])
        catalog.failPages = []
        await model.restart()
        #expect(model.phase == .showing)
        #expect(model.current?.id == 51)
    }

    @Test func nextWaitsForThePageAlreadyLoading() async {
        let catalog = FakeCatalog(count: 4, pageSize: 2)
        let gate = PageGate(page: 2)
        let model = MetconFeedViewModel(api: gate.api(catalog.api), track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        // Moving to the page's last card prefetches page 2, which hangs.
        let first = Task { await model.next() }
        await settle { gate.waiting }
        #expect(model.current?.id == 2)
        // Next on the last loaded card, while page 2 is still on its way.
        let second = Task { await model.next() }
        await settle { false }
        #expect(model.phase == .showing)
        gate.open()
        await first.value
        await second.value
        #expect(model.phase == .showing)
        #expect(model.current?.id == 3)
    }

    @Test func aTapFromBeforeAFilterChangeDoesNotAdvanceTheNewFeed() async {
        let catalog = FakeCatalog(count: 4, pageSize: 2)
        let gate = PageGate(page: 2)
        let model = MetconFeedViewModel(api: gate.api(catalog.api), track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        // Moving to id 2 prefetches page 2, which hangs.
        let first = Task { await model.next() }
        await settle { gate.waiting }
        let late = Task { await model.next() }
        await settle { false }
        let amrap = FilterOption(format: .amrap)
        await model.setFilter(.format, to: amrap)
        #expect(model.index == 0)
        gate.open()
        await first.value
        await late.value
        #expect(model.index == 0)
        #expect(model.current?.id == 2)
    }

    /// The catalog's API with page 1's next read held until `release()`.
    private func holdingPageOne(_ catalog: FakeCatalog) -> (api: MetconFeedAPI, hold: () -> Void, waiting: () -> Bool, release: () -> Void) {
        var api = catalog.api
        let base = api.loadPage
        var armed = false
        var held: CheckedContinuation<Void, Never>?
        api.loadPage = { page, limit, filter in
            if page == 1, armed {
                armed = false
                await withCheckedContinuation { held = $0 }
            }
            return try await base(page, limit, filter)
        }
        return (api, { armed = true }, { held != nil }, { held?.resume(); held = nil })
    }

    @Test func nextWaitsForTheQueueAnExclusionIsRebuilding() async {
        // Pages of 4; page 1 (1-4) is loaded, 2 and 3 aren't. Excluding Thrusters
        // (the even workouts) leaves 1 and 3 loaded while page 1 is re-read.
        let catalog = FakeCatalog(count: 12, pageSize: 4)
        let held = holdingPageOne(catalog)
        let model = MetconFeedViewModel(api: held.api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        try? await model.setMovementExcluded(200, true)
        held.hold()
        let exclusion = Task { await model.movementExcluded(200, name: "Thrusters") }
        await settle { held.waiting() }
        // To 3, already loaded. Not awaited: its prefetch waits for the held page.
        let first = Task { await model.next() }
        await settle { model.current?.id == 3 }
        #expect(model.current?.id == 3)
        let tap = Task { await model.next() } // the last loaded card: must wait, not finish
        await settle { false }
        #expect(model.phase == .showing)
        held.release()
        await exclusion.value
        await first.value
        await tap.value
        #expect(model.phase == .showing)
        #expect(model.current?.id == 5)
    }

    @Test func aFilterChangeDuringAnExclusionKeepsTheNewFeed() async {
        let catalog = FakeCatalog(count: 12, pageSize: 4)
        let held = holdingPageOne(catalog)
        let model = MetconFeedViewModel(api: held.api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        try? await model.setMovementExcluded(200, true)
        held.hold()
        let exclusion = Task { await model.movementExcluded(200, name: "Thrusters") }
        await settle { held.waiting() }
        await model.setFilter(.format, to: FilterOption(format: .emom))
        #expect(model.phase == .showing)
        held.release()
        await exclusion.value
        // The older exclusion must not end or empty the new pass.
        #expect(model.phase == .showing)
        #expect(model.current != nil)
    }

    @Test func excludingRenumbersThePagesSoNothingIsSkipped() async {
        // Page 1 is 1-4. Excluding Thrusters (every even workout) moves 5 and 7
        // onto the server's page 1, which the feed already used.
        let catalog = FakeCatalog(count: 8, pageSize: 4)
        let model = feed(catalog)
        await model.start()
        try? await model.setMovementExcluded(200, true)
        await model.movementExcluded(200, name: "Thrusters")
        var seen = [model.current!.id]
        while model.phase == .showing {
            await model.next()
            if let id = model.current?.id { seen.append(id) }
        }
        #expect(model.phase == .finished)
        #expect(seen == [1, 3, 5, 7])
    }

    @Test func excludingWithNoConnectionStopsInsteadOfRetrying() async {
        let catalog = FakeCatalog(count: 8, pageSize: 4)
        catalog.failPages = [2]
        let model = feed(catalog)
        await model.start()
        // Page 2's prefetches fail quietly; page 1's cards still show.
        for _ in 0..<3 { await model.next() }
        #expect(model.current?.id == 4)
        catalog.failPages = [1, 2]
        let calls = catalog.pageCalls.count
        await model.movementExcluded(200, name: "Thrusters")
        // 1 and 3 stay behind the current card; nothing after it can load.
        #expect(model.phase == .failed("down"))
        #expect(catalog.pageCalls.count - calls == 2)
    }

    // MARK: Equipment

    private let kettlebells = RequiredEquipment(id: 1, name: "Kettlebells")
    private let rower = RequiredEquipment(id: 2, name: "Rower")

    /// Every card from the current one to the end of the pass.
    private func rest(of model: MetconFeedViewModel) async -> [Int] {
        var seen = [model.current?.id].compactMap { $0 }
        while model.phase == .showing {
            await model.next()
            if let id = model.current?.id { seen.append(id) }
        }
        return seen
    }

    @Test func aMissingPieceLeavesTheGymAndDropsWhatNeedsIt() async {
        let catalog = FakeCatalog(count: 12, pageSize: 4)
        var events: [AnalyticsEvent] = []
        let model = feed(catalog, track: { events.append($0) })
        await model.start()
        await model.next()
        #expect(model.current?.id == 2)
        await model.removeEquipment(rower)
        #expect(catalog.equipmentCalls.map(\.available) == [false])
        #expect(model.lastRemovedEquipment == rower)
        #expect(events.contains(.equipmentRemoved(equipmentId: 2, source: "metcon_feed")))
        #expect(await rest(of: model) == [3, 5, 7, 9, 11])
    }

    @Test func undoReturnsToTheCardAndTheRestComeRoundAgain() async {
        let catalog = FakeCatalog(count: 8, pageSize: 4)
        var events: [AnalyticsEvent] = []
        let model = feed(catalog, track: { events.append($0) })
        await model.start()
        await model.next()
        await model.removeEquipment(rower)
        #expect(model.current?.id == 3)
        await model.undoRemoveEquipment()
        #expect(catalog.missing.isEmpty)
        #expect(model.lastRemovedEquipment == nil)
        #expect(events.contains(.equipmentRestored(equipmentId: 2, source: "metcon_feed")))
        let seen = await rest(of: model)
        #expect(seen.first == 2)
        #expect(seen.sorted() == Array(2...8)) // 1 was already behind; none repeat
    }

    @Test func undoBringsBackAFeedItEmptied() async {
        let catalog = FakeCatalog(count: 3)
        let model = feed(catalog)
        await model.start()
        await model.removeEquipment(kettlebells)
        #expect(model.phase == .empty)
        #expect(!model.hasFilters)
        await model.undoRemoveEquipment()
        #expect(model.phase == .showing)
        #expect(await rest(of: model) == [1, 2, 3])
    }

    @Test func undoAfterAFilterChangeStartsOverWithThePiece() async {
        let catalog = FakeCatalog(count: 6)
        let model = feed(catalog)
        await model.start()
        await model.removeEquipment(rower)
        await model.setFilter(.format, to: FilterOption(format: .amrap))
        #expect(model.phase == .empty) // the AMRAPs all need the rower
        await model.undoRemoveEquipment()
        #expect(model.items.map(\.id) == [2, 4, 6])
    }

    @Test func nothingElseIsRemovedWhileAnUndoIsSaving() async {
        let catalog = FakeCatalog(count: 6)
        var api = catalog.api
        let base = api.setEquipmentAvailable
        var held: CheckedContinuation<Void, Never>?
        api.setEquipmentAvailable = { id, available in
            if available { await withCheckedContinuation { held = $0 } }
            try await base(id, available)
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        await model.next()
        await model.removeEquipment(rower) // takes away 2
        let undo = Task { await model.undoRemoveEquipment() }
        await settle { held != nil }
        await model.removeEquipment(kettlebells) // ignored: the Undo is still saving
        #expect(model.current?.id == 3)
        held?.resume()
        await undo.value
        // The rower's own card is back, and nothing is missing.
        #expect(model.current?.id == 2)
        #expect(catalog.missing.isEmpty)
        // Once it's saved, pieces can be removed again.
        await model.removeEquipment(rower)
        #expect(catalog.missing == [2])
    }

    @Test func theFixturePickerLeavesOutWhatTheGymLacks() async throws {
        let fixtures = MetconFeedAPI.fixtures
        try await fixtures.setEquipmentAvailable(2, false) // Barbell: every Thrusters workout
        let names = try await fixtures.searchMovements(FeedFilter(), "").map(\.name)
        try await fixtures.setEquipmentAvailable(2, true)
        #expect(names.contains("Burpees"))
        #expect(!names.contains("Thrusters"))
    }

    @Test func aPieceThatCouldNotBeSavedChangesNothing() async {
        let catalog = FakeCatalog(count: 4)
        catalog.failEquipment = true
        let model = feed(catalog)
        await model.start()
        await model.removeEquipment(rower)
        #expect(model.items.map(\.id) == [1, 2, 3, 4])
        #expect(model.lastRemovedEquipment == nil)
        #expect(model.exclusionError != nil)
    }

    @Test func aFailedEquipmentUndoSaysSo() async {
        let catalog = FakeCatalog(count: 4)
        let model = feed(catalog)
        await model.start()
        await model.removeEquipment(rower)
        catalog.failEquipment = true
        await model.undoRemoveEquipment()
        #expect(model.exclusionError != nil)
        #expect(model.items.map(\.id) == [1, 3])
    }

    @Test func theFilterBarLoadsAsOne() async {
        let catalog = FakeCatalog(count: 4)
        let model = feed(catalog)
        #expect(model.filterBarState == .loading)
        #expect(model.filterOptions.isEmpty)
        await model.start()
        #expect(model.filterBarState == .ready)
        #expect(Set(model.filterOptions.keys) == [.format, .duration])
    }

    @Test func filtersThatFailedToLoadAreTriedAgain() async {
        let catalog = FakeCatalog(count: 4)
        var menuDown = true
        var menuCalls = 0
        var api = catalog.api
        let base = api.durations
        api.durations = { filter in
            menuCalls += 1
            if menuDown { throw GraphQLCallError(message: "down", code: nil) }
            return try await base(filter)
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        #expect(model.phase == .showing)
        #expect(model.filterBarState == .unavailable)
        #expect(model.filterOptions.isEmpty)

        // Appearing again retries, and so does the bar's Retry chip.
        await model.start()
        #expect(model.filterBarState == .unavailable)
        menuDown = false
        await model.retryFilters()
        #expect(model.filterBarState == .ready)
        #expect(model.filterOptions[.format] != nil)
        #expect(menuCalls == 3)

        // Loaded once, it isn't asked for again.
        await model.restart()
        #expect(menuCalls == 3)
    }

    @Test func startingOverRetriesFiltersThatFailed() async {
        let catalog = FakeCatalog(count: 4)
        var menuDown = true
        var api = catalog.api
        let base = api.durations
        api.durations = { filter in
            if menuDown { throw GraphQLCallError(message: "down", code: nil) }
            return try await base(filter)
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        #expect(model.filterBarState == .unavailable)
        menuDown = false
        await model.restart()
        #expect(model.filterBarState == .ready)
    }

    @Test func filterOptionsAreWhatTheServerOffers() async {
        let catalog = FakeCatalog(count: 4)
        let model = feed(catalog)
        await model.start()
        // Formats come from their counts, in menu order; the rest count 0.
        #expect(model.filterOptions[.format]?.map(\.format) == [.amrap, .emom])
        // Duration's bands are the server's, as given.
        #expect(model.filterOptions[.duration]?.map(\.duration) == [under5, fiveTo15])
    }

    @Test func durationsAreOfferedWithoutTheirOwnPickWhichStays() async {
        let catalog = FakeCatalog(count: 4)
        var api = catalog.api
        var contexts: [FeedFilter] = []
        api.durations = { filter in
            contexts.append(filter)
            // The other filters leave nothing under 5 minutes.
            return filter.format == nil ? [under5, fiveTo15] : [fiveTo15]
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        await model.setFilter(.duration, to: FilterOption(duration: under5))
        #expect(contexts.last?.duration == nil)
        await model.setFilter(.format, to: FilterOption(format: .emom))
        // The picked band stays, in its place, so its chip keeps its label.
        #expect(model.filterOptions[.duration]?.map(\.duration) == [under5, fiveTo15])
    }

    @Test func aBandTheServerRewordsStaysOneRowWhilePicked() async {
        let catalog = FakeCatalog(count: 4)
        var api = catalog.api
        let reworded = FeedDuration(key: under5.key, label: "Less than 6 min", minSeconds: nil, belowSeconds: 360)
        var offered = [under5, fiveTo15]
        api.durations = { _ in offered }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        await model.setFilter(.duration, to: FilterOption(duration: under5))
        offered = [reworded, fiveTo15]
        await model.refreshFilterOptions()
        // The pick matches its row, as the feed is using it.
        #expect(model.filterOptions[.duration]?.map(\.duration) == [under5, fiveTo15])
        #expect(model.filterSelection[.duration]?.duration == under5)
        // Once it's cleared, the server's new wording shows.
        await model.setFilter(.duration, to: nil)
        #expect(model.filterOptions[.duration]?.map(\.duration) == [reworded, fiveTo15])
    }

    @Test func formatCountsThatFailOfferRetryNotAnEmptyMenu() async {
        let catalog = FakeCatalog(count: 4)
        var api = catalog.api
        var down = true
        let base = api.formatCounts
        api.formatCounts = { filter in
            if down { throw GraphQLCallError(message: "down", code: nil) }
            return try await base(filter)
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        #expect(model.phase == .showing)
        #expect(model.filterBarState == .unavailable)
        down = false
        await model.retryFilters()
        #expect(model.filterBarState == .ready)
        #expect(model.filterOptions[.format]?.map(\.format) == [.amrap, .emom])
    }

    @Test func formatsAreCountedWithoutTheirOwnPick() async {
        let catalog = FakeCatalog(count: 4)
        var api = catalog.api
        var contexts: [FeedFilter] = []
        let base = api.formatCounts
        api.formatCounts = { filter in
            contexts.append(filter)
            return try await base(filter)
        }
        let model = MetconFeedViewModel(api: api, track: { _ in }, shuffle: { $0 }, shuffleItems: { $0 })
        await model.start()
        await model.setFilter(.format, to: FilterOption(format: .emom))
        #expect(contexts.last?.format == nil)
        // The picked format stays offered, so its chip keeps its label.
        #expect(model.filterOptions[.format]?.contains { $0.format == .emom } == true)
    }

    @Test func skippingSendsTheCardsTimeAndPosition() async {
        let catalog = FakeCatalog(count: 3)
        var events: [AnalyticsEvent] = []
        var clock = Date(timeIntervalSince1970: 0)
        let model = feed(catalog, track: { events.append($0) }, now: { clock })
        await model.start()
        clock = clock.addingTimeInterval(7)
        await model.next()
        guard case let .metconSkipped(info, seconds)? = events.last else {
            Issue.record("no skip event"); return
        }
        #expect(info.workoutId == 1)
        #expect(info.position == 0)
        #expect(info.source == "feed")
        #expect(seconds == 7)
        #expect(model.analyticsContext.position == 1)
    }
}

struct MetconEventTests {
    private let info = MetconEventInfo(workoutId: 7, format: "AMRAP 12", tags: ["amrap"], source: "feed", position: 2, filterTags: ["amrap"])

    @Test func names() {
        #expect(AnalyticsEvent.metconViewed(info).name == "metcon_viewed")
        #expect(AnalyticsEvent.metconSkipped(info, secondsOnCard: 3).name == "metcon_skipped")
        #expect(AnalyticsEvent.metconSaved(info, saved: true).name == "metcon_saved")
        #expect(AnalyticsEvent.metconSaved(info, saved: false).name == "metcon_unsaved")
        #expect(AnalyticsEvent.metconStarted(info).name == "metcon_started")
        #expect(AnalyticsEvent.metconCompleted(info, durationSeconds: nil, rpe: nil, withScore: false).name == "metcon_completed")
        #expect(AnalyticsEvent.feedFilterChanged(filterTags: [], movementIds: []).name == "feed_filter_changed")
        #expect(AnalyticsEvent.equipmentRemoved(equipmentId: 1, source: "metcon_feed").name == "equipment_removed")
        #expect(AnalyticsEvent.equipmentRestored(equipmentId: 1, source: "metcon_feed").name == "equipment_restored")
    }

    @Test func properties() {
        #expect(AnalyticsEvent.metconSkipped(info, secondsOnCard: 3).properties == [
            "workout_id": 7, "format": "AMRAP 12", "tags": ["amrap"], "source": "feed",
            "feed_position": 2, "filter_tags": ["amrap"], "filter_movement_ids": [Int](), "seconds_on_card": 3,
        ])
        let saved = MetconEventInfo(workoutId: 7, format: nil, tags: [], source: "saved")
        #expect(AnalyticsEvent.metconCompleted(saved, durationSeconds: 300, rpe: 8, withScore: true).properties == [
            "workout_id": 7, "tags": [String](), "source": "saved", "filter_tags": [String](), "filter_movement_ids": [Int](),
            "duration_seconds": 300, "rpe": 8, "with_score": true,
        ])
    }
}

@MainActor
struct AccountProfileTests {
    @Test func usernameRuleMatchesTheServer() {
        #expect(AccountProfileViewModel.usernameProblem("ada_l.1") == nil)
        #expect(AccountProfileViewModel.usernameProblem("  Ada ") == nil)
        #expect(AccountProfileViewModel.usernameProblem("") == nil)
        #expect(AccountProfileViewModel.usernameProblem("ab") != nil)
        #expect(AccountProfileViewModel.usernameProblem("has space") != nil)
        #expect(AccountProfileViewModel.usernameProblem("dash-name") != nil)
        #expect(AccountProfileViewModel.usernameProblem(String(repeating: "a", count: 21)) != nil)
    }

    @Test func savesNormalizedAndShowsATakenUsernameOnTheField() async {
        var sent: AccountProfile?
        var taken = true
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "Ada", lastName: "L", username: "", email: "a@x.com") },
            save: { profile in
                sent = profile
                if taken { throw GraphQLCallError(message: "That username is taken.", code: "USERNAME_TAKEN") }
                return profile
            },
            deleteAccount: { _ in },
            requestAppleCode: { .unavailable }
        ))
        await model.load()
        #expect(!model.canSave)
        model.draft.username = " Ada_L "
        #expect(model.canSave)
        await model.save()
        #expect(sent?.username == "ada_l")
        #expect(model.usernameError == "That username is taken.")
        #expect(model.errorMessage == nil)
        taken = false
        await model.save()
        #expect(model.usernameError == nil)
        #expect(model.didSave)
        #expect(!model.hasChanges)
    }

    @Test func appleAccountSendsAFreshCodeWhenDeleting() async {
        var sent: [String?] = []
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "", lastName: "", username: "", email: "", signedInWithApple: true) },
            save: { $0 },
            deleteAccount: { sent.append($0) },
            requestAppleCode: { .code("apple-code") }
        ))
        await model.load()
        #expect(await model.deleteAccount())
        #expect(sent == ["apple-code"])
    }

    @Test func closingApplesSheetCancelsTheDelete() async {
        var deleted = false
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "", lastName: "", username: "", email: "", signedInWithApple: true) },
            save: { $0 },
            deleteAccount: { _ in deleted = true },
            requestAppleCode: { .canceled }
        ))
        await model.load()
        #expect(await model.deleteAccount() == false)
        #expect(!deleted)
        #expect(model.errorMessage == nil)
    }

    @Test func appleAccountStillDeletesWithoutACode() async {
        var sent: [String?] = ["unset"]
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "", lastName: "", username: "", email: "", signedInWithApple: true) },
            save: { $0 },
            deleteAccount: { sent = [$0] },
            requestAppleCode: { .unavailable }
        ))
        await model.load()
        #expect(await model.deleteAccount())
        #expect(sent == [nil])
    }

    @Test func otherAccountsNeverAskApple() async {
        var asked = false
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "", lastName: "", username: "", email: "") },
            save: { $0 },
            deleteAccount: { _ in },
            requestAppleCode: { asked = true; return .canceled }
        ))
        await model.load()
        #expect(await model.deleteAccount())
        #expect(!asked)
    }

    @Test func deleteReportsFailure() async {
        let model = AccountProfileViewModel(api: AccountProfileAPI(
            load: { AccountProfile(firstName: "", lastName: "", username: "", email: "") },
            save: { $0 },
            deleteAccount: { _ in throw GraphQLCallError(message: "nope", code: nil) },
            requestAppleCode: { .unavailable }
        ))
        #expect(await model.deleteAccount() == false)
        #expect(model.errorMessage != nil)
    }
}
