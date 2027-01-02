//
//  MetconFeedAPI+Live.swift
//  wodAI
//
//  The feed's calls on the shared Apollo client.
//

import Foundation
import Apollo
import ApolloAPI
import WodAiAPI

extension MetconFeedAPI {
    static let live = MetconFeedAPI(
        loadPage: { page, limit, filter in
            let query = HIITWorkoutsQuery(
                page: .some(page),
                limit: .some(limit),
                exerciseIds: list(filter.exerciseIds),
                metconFormat: format(filter.format),
                duration: range(filter.duration)
            )
            let data = try await GraphQLCall.fetch(query, operation: "HIITWorkouts").hiitWorkouts
            return MetconFeedPage(items: data.data.map(item), totalPages: data.totalPages)
        },
        durations: { filter in
            let query = AvailableDurationsQuery(exerciseIds: list(filter.exerciseIds), metconFormat: format(filter.format))
            return try await GraphQLCall.fetch(query, operation: "AvailableDurations").availableDurations
                .map { FeedDuration(key: $0.key, label: $0.label, minSeconds: $0.minSeconds, belowSeconds: $0.belowSeconds) }
        },
        formatCounts: { filter in
            let query = AvailableFormatsQuery(exerciseIds: list(filter.exerciseIds), duration: range(filter.duration))
            let formats = try await GraphQLCall.fetch(query, operation: "AvailableFormats").availableFormats
            // A format this app doesn't know yet is left out of the menu.
            let known = formats.compactMap { facet in FeedFormat(rawValue: facet.format.rawValue).map { ($0, facet.count) } }
            return Dictionary(known, uniquingKeysWith: { first, _ in first })
        },
        searchMovements: { filter, search in
            let query = CatalogMovementsQuery(
                exerciseIds: list(filter.exerciseIds),
                search: search.isEmpty ? .none : .some(search),
                limit: .some(60),
                metconFormat: format(filter.format),
                duration: range(filter.duration)
            )
            return try await GraphQLCall.fetch(query, operation: "CatalogMovements").catalogMovements
                .map { FeedMovement(id: $0.id, name: $0.name, count: $0.count) }
        },
        setMovementExcluded: { exerciseId, excluded in
            _ = try await GraphQLCall.perform(
                SetMovementExcludedMutation(exerciseId: exerciseId, excluded: excluded),
                operation: "SetMovementExcluded"
            )
        },
        setEquipmentAvailable: { equipmentId, available in
            _ = try await GraphQLCall.perform(
                SetEquipmentAvailableMutation(equipmentId: equipmentId, available: available),
                operation: "SetEquipmentAvailable"
            )
            // The Equipment page reads the shared manager.
            await MainActor.run { GymProfileManager.shared.loadProfiles() }
        }
    )

    /// An empty list goes as "not given".
    private static func list(_ ids: [Int]) -> GraphQLNullable<[Int]> {
        ids.isEmpty ? .none : .some(ids)
    }

    /// No format goes as "not given".
    private static func format(_ format: FeedFormat?) -> GraphQLNullable<GraphQLEnum<WodAiAPI.MetconFormat>> {
        guard let format, let value = WodAiAPI.MetconFormat(rawValue: format.rawValue) else { return .none }
        return .some(.case(value))
    }

    /// No duration goes as "not given", and so does an open end.
    private static func range(_ duration: FeedDuration?) -> GraphQLNullable<WodAiAPI.DurationRangeInput> {
        guard let duration else { return .none }
        return .some(DurationRangeInput(
            minSeconds: duration.minSeconds.map { .some($0) } ?? .none,
            belowSeconds: duration.belowSeconds.map { .some($0) } ?? .none
        ))
    }

    private static func item(_ workout: HIITWorkoutsQuery.Data.HiitWorkouts.Datum) -> HIITWorkoutItem {
        var item = HIITWorkoutItem(
            id: workout.id,
            format: workout.format,
            displayText: workout.displayText,
            stimulus: workout.stimulus,
            constraintType: workout.constraintType,
            constraintMagnitude: workout.constraintMagnitude,
            timeCap: workout.timeCap,
            timingScheme: workout.timingScheme.flatMap { WodTimerConfig(fragment: $0) },
            tags: (workout.tags ?? []).map { HIITWorkoutTag(id: $0.id, name: $0.name) },
            name: workout.name,
            lines: workout.prescriptions.map { HIITLine(fragment: $0.fragments.hiitLineFields) },
            parts: workout.parts.map {
                HIITPartHeader(id: $0.id, order: $0.order, format: $0.format, restAfterSeconds: $0.restAfterSeconds)
            }
        )
        item.metconFormat = workout.metconFormat.flatMap { FeedFormat(rawValue: $0.rawValue) }
        item.formatHeader = workout.formatHeader
        item.formatFooter = workout.formatFooter
        item.requiredEquipment = workout.requiredEquipment.map { RequiredEquipment(id: $0.id, name: $0.name) }
        return item
    }
}
