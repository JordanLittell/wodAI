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
//  saved to the account; until the account accepts it, it's kept as pending
//  (UserDefaults) and retried on the next open instead of being overwritten
//  by the account's older unit. A read that returns after the phone's unit
//  changed is ignored. The phone's unit keeps working offline.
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

    static let pendingKey = "weightUnitPending"

    /// The phone's unit: what the athlete picked, else the region's default.
    var local: WeightUnit {
        defaults.string(forKey: WeightUnit.storageKey).flatMap(WeightUnit.init(rawValue:)) ?? WeightUnit.localeDefault
    }

    /// A choice made on the phone that the account hasn't accepted yet.
    var pending: WeightUnit? {
        defaults.string(forKey: Self.pendingKey).flatMap(WeightUnit.init(rawValue:))
    }

    /// App open: send a pending choice, else take the account's unit, or give
    /// the account the phone's.
    func pull() async {
        if let pending {
            await send(pending)
            return
        }
        let before = local
        do {
            if let account = try await api.load() {
                // The athlete changed it while this read was out: theirs stands.
                guard pending == nil, local == before else { return }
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
        defaults.set(unit.rawValue, forKey: Self.pendingKey)
        await send(unit)
    }

    /// Saves `unit` and clears it from pending, unless a newer choice took its
    /// place meanwhile. A failure leaves it pending for the next open.
    private func send(_ unit: WeightUnit) async {
        do {
            try await api.save(unit)
            if pending == unit { defaults.removeObject(forKey: Self.pendingKey) }
        } catch {
            // Offline: retried on the next open.
        }
    }
}
