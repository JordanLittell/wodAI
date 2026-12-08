//
//  MetconFeedAPI+Fixtures.swift
//  wodAI
//
//  A small catalog for previews and `-uiTesting`: no network, every filter
//  option available. Workouts are named "UI Metcon 1"… so tests can read them.
//  Every workout has Burpees; odd ones also have Thrusters, even ones Pull-Ups.
//

import Foundation

extension MetconFeedAPI {
    static let fixtures: MetconFeedAPI = {
        let tagNames = FilterDimension.allCases.flatMap { $0.options.map(\.tagName) }
        let tagIds = Dictionary(uniqueKeysWithValues: tagNames.enumerated().map { ($1, $0 + 1) })
        let formats = ["AMRAP 12", "For Time", "EMOM 10", "Tabata"]
        let formatTags = ["amrap", "for-time", "emom", "tabata"]
        let burpees = FeedMovement(id: 1, name: "Burpees")
        let thrusters = FeedMovement(id: 2, name: "Thrusters")
        let pullUps = FeedMovement(id: 3, name: "Pull-Ups")
        func movements(_ n: Int) -> [FeedMovement] { [burpees, n.isMultiple(of: 2) ? pullUps : thrusters] }
        let workouts: [HIITWorkoutItem] = (1...8).map { n in
            let tag = formatTags[(n - 1) % formatTags.count]
            return HIITWorkoutItem(
                id: n,
                format: formats[(n - 1) % formats.count],
                displayText: "\(formats[(n - 1) % formats.count])\n10 Burpees\n15 Kettlebell Swings (53/35 lb)\n20 Wall Balls (20/14 lb)",
                stimulus: "Steady, sustainable pace.",
                constraintType: "time",
                constraintMagnitude: 600,
                timeCap: nil,
                timingScheme: nil,
                tags: [HIITWorkoutTag(id: tagIds[tag] ?? 0, name: tag)],
                name: "UI Metcon \(n)"
            )
        }
        return MetconFeedAPI(
            loadPage: { page, limit, filter in
                let matching = workouts.filter { workout in
                    filter.tagIds.allSatisfy { id in workout.tags.contains { $0.id == id } }
                        && filter.exerciseIds.allSatisfy { id in movements(workout.id).contains { $0.id == id } }
                }
                let pages = Int((Double(matching.count) / Double(limit)).rounded(.up))
                let start = (page - 1) * limit
                let slice = start < matching.count ? Array(matching[start..<min(start + limit, matching.count)]) : []
                return MetconFeedPage(items: slice, totalPages: pages)
            },
            loadTagCatalog: { tagIds },
            tagCounts: { _ in Dictionary(uniqueKeysWithValues: tagNames.map { ($0, 1) }) },
            searchMovements: { filter, search in
                let matching = workouts.map(\.id).filter { n in
                    filter.exerciseIds.allSatisfy { id in movements(n).contains { $0.id == id } }
                }
                var counts: [FeedMovement: Int] = [:]
                for n in matching { for m in movements(n) { counts[m, default: 0] += 1 } }
                return counts
                    .filter { !filter.exerciseIds.contains($0.key.id) }
                    .filter { search.isEmpty || $0.key.name.localizedCaseInsensitiveContains(search) }
                    .map { FeedMovement(id: $0.key.id, name: $0.key.name, count: $0.value) }
                    .sorted { ($0.count ?? 0, $1.name) > ($1.count ?? 0, $0.name) }
            },
            setMovementExcluded: { _, _ in }
        )
    }()
}
