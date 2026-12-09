//
//  WeightUnitSync.swift
//  wodAI
//
//  Keeps the athlete's lb/kg choice (WeightUnit, read from UserDefaults
//  everywhere weights are shown) in step with their account (User.weightUnit),
//  so it follows them to a new phone or a reinstall.
//
//  On app open: the account's unit wins; an account without one (picked
//  before it was saved there) gets the phone's. A change on the profile is
//  saved to the account. Failures are left for the next open: the phone's
//  unit keeps working offline.
//

import Foundation
import WodAiAPI

struct WeightUnitAPI {
    /// The account's unit; nil when it has none yet.
    var load: () async throws -> WeightUnit?
    var save: (WeightUnit) async throws -> Void

    static let live = WeightUnitAPI(
        load: {
            let user = try await GraphQLCall.fetch(UserWeightUnitQuery(), operation: "UserWeightUnit").user
            return user?.weightUnit.flatMap { WeightUnit(rawValue: $0.rawValue) }
        },
        save: { unit in
            _ = try await GraphQLCall.perform(
                SetWeightUnitMutation(unit: GraphQLEnum(rawValue: unit.rawValue)),
                operation: "SetWeightUnit"
            )
        }
    )

    /// No server (UI tests, previews).
    static let off = WeightUnitAPI(load: { nil }, save: { _ in })
}

@MainActor
struct WeightUnitSync {
    let api: WeightUnitAPI
    var defaults: UserDefaults = .standard

    /// The phone's unit: what the athlete picked, else the region's default.
    var local: WeightUnit {
        defaults.string(forKey: WeightUnit.storageKey).flatMap(WeightUnit.init(rawValue:)) ?? WeightUnit.localeDefault
    }

    /// App open: take the account's unit, or give the account the phone's.
    func pull() async {
        do {
            if let account = try await api.load() {
                if account != local { defaults.set(account.rawValue, forKey: WeightUnit.storageKey) }
            } else {
                try await api.save(local)
            }
        } catch {
            // Offline: the phone's unit stands until the next open.
        }
    }

    /// The athlete changed it on the profile.
    func push(_ unit: WeightUnit) async {
        try? await api.save(unit)
    }
}
