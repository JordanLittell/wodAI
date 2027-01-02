//
//  MetconFeedAPI+Fixtures.swift
//  wodAI
//
//  A small catalog for previews and `-uiTesting`: no network, one
//  Duration option (every workout is 10 minutes), and the formats the workouts have (AMRAP, For Time,
//  EMOM, Tabata). Workouts are named "UI Metcon 1"… so tests can read them.
//  Every workout has Burpees; odd ones also have Thrusters, even ones Pull-Ups.
//  Each has structured lines with a 24 kg swing, and odd ones a 95 lb
//  thruster, so the card shows loads (and the lb/kg preference can be seen).
//  Every workout needs Kettlebells; odd ones also a Barbell, even ones a
//  Pull-Up Bar. Pieces taken out of the gym are remembered while the app runs.
//

import Foundation

/// The fixtures' gym: what the athlete said they don't have.
private final class FixtureGym {
    var missing = Set<Int>()
}

extension MetconFeedAPI {
    static let fixtures: MetconFeedAPI = {
        let tenMinutes = FeedDuration(key: "5-15-min", label: "5–15 min", minSeconds: 300, belowSeconds: 900)
        let formats = ["AMRAP 12", "For Time", "EMOM 10", "Tabata"]
        let feedFormats: [FeedFormat] = [.amrap, .forTime, .emom, .tabata]
        let burpees = FeedMovement(id: 1, name: "Burpees")
        let thrusters = FeedMovement(id: 2, name: "Thrusters")
        let pullUps = FeedMovement(id: 3, name: "Pull-Ups")
        func movements(_ n: Int) -> [FeedMovement] { [burpees, n.isMultiple(of: 2) ? pullUps : thrusters] }
        func lines(_ n: Int) -> [HIITLine] {
            func line(_ number: Int, _ id: Int, _ name: String, _ amount: Double, load: Double? = nil, unit: String? = nil) -> HIITLine {
                HIITLine(line: number, partId: nil, exerciseId: id, name: name, patterns: "", amount: amount,
                         amountUnit: "reps", max: false, load: load, loadUnit: unit, loads: load == nil ? [] : ["weight"])
            }
            let second = n.isMultiple(of: 2)
                ? line(2, pullUps.id, "Pull-Ups", 9)
                : line(2, thrusters.id, "Thrusters", 9, load: 95, unit: "lb")
            return [line(1, burpees.id, "Burpees", 10), second, line(3, 4, "Kettlebell Swings", 15, load: 24, unit: "kg")]
        }
        let gym = FixtureGym()
        let kettlebells = RequiredEquipment(id: 1, name: "Kettlebells")
        let barbell = RequiredEquipment(id: 2, name: "Barbell")
        let pullUpBar = RequiredEquipment(id: 3, name: "Pull-Up Bar")
        let workouts: [HIITWorkoutItem] = (1...8).map { n in
            var item = HIITWorkoutItem(
                id: n,
                format: formats[(n - 1) % formats.count],
                displayText: "\(formats[(n - 1) % formats.count])\n10 Burpees\n9 \(n.isMultiple(of: 2) ? "Pull-Ups" : "Thrusters (95 lb)")\n15 Kettlebell Swings (24 kg)",
                stimulus: "Steady, sustainable pace.",
                constraintType: "time",
                constraintMagnitude: 600,
                timeCap: nil,
                timingScheme: nil,
                tags: [],
                name: "UI Metcon \(n)"
            )
            item.lines = lines(n)
            item.metconFormat = feedFormats[(n - 1) % feedFormats.count]
            item.requiredEquipment = n.isMultiple(of: 2) ? [kettlebells, pullUpBar] : [barbell, kettlebells]
            return item
        }
        return MetconFeedAPI(
            loadPage: { page, limit, filter in
                let matching = workouts.filter { workout in
                    gym.missing.isDisjoint(with: workout.requiredEquipment.map(\.id))
                        && (filter.duration == nil || filter.duration == tenMinutes)
                        && (filter.format == nil || workout.metconFormat == filter.format)
                        && filter.exerciseIds.allSatisfy { id in movements(workout.id).contains { $0.id == id } }
                }
                let pages = Int((Double(matching.count) / Double(limit)).rounded(.up))
                let start = (page - 1) * limit
                let slice = start < matching.count ? Array(matching[start..<min(start + limit, matching.count)]) : []
                return MetconFeedPage(items: slice, totalPages: pages)
            },
            durations: { _ in [tenMinutes] },
            formatCounts: { filter in
                let matching = workouts.filter { workout in
                    gym.missing.isDisjoint(with: workout.requiredEquipment.map(\.id))
                        && filter.exerciseIds.allSatisfy { id in movements(workout.id).contains { $0.id == id } }
                }
                return Dictionary(grouping: matching.compactMap(\.metconFormat), by: { $0 }).mapValues(\.count)
            },
            searchMovements: { filter, search in
                let matching = workouts.filter { workout in
                    gym.missing.isDisjoint(with: workout.requiredEquipment.map(\.id))
                        && filter.exerciseIds.allSatisfy { id in movements(workout.id).contains { $0.id == id } }
                }.map(\.id)
                var counts: [FeedMovement: Int] = [:]
                for n in matching { for m in movements(n) { counts[m, default: 0] += 1 } }
                return counts
                    .filter { !filter.exerciseIds.contains($0.key.id) }
                    .filter { search.isEmpty || $0.key.name.localizedCaseInsensitiveContains(search) }
                    .map { FeedMovement(id: $0.key.id, name: $0.key.name, count: $0.value) }
                    .sorted { ($0.count ?? 0, $1.name) > ($1.count ?? 0, $0.name) }
            },
            setMovementExcluded: { _, _ in },
            setEquipmentAvailable: { id, available in
                if available { gym.missing.remove(id) } else { gym.missing.insert(id) }
            }
        )
    }()
}
