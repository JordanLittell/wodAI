//
//  WeightUnitSyncTests.swift
//  wodAITests
//
//  The lb/kg choice follows the account: the account's unit wins on open, an
//  account without one gets the phone's, and offline leaves the phone alone.
//

import Foundation
import Testing
@testable import wodAI

@MainActor
struct WeightUnitSyncTests {
    private struct Offline: Error {}

    private func defaults(_ unit: WeightUnit?) -> UserDefaults {
        let name = "WeightUnitSyncTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        if let unit { defaults.set(unit.rawValue, forKey: WeightUnit.storageKey) }
        return defaults
    }

    @Test func theAccountsUnitWins() async {
        let phone = defaults(.lb)
        await WeightUnitSync(api: WeightUnitAPI(load: { .kg }, save: { _ in }), defaults: phone).pull()
        #expect(phone.string(forKey: WeightUnit.storageKey) == "kg")
    }

    @Test func anAccountWithoutOneGetsThePhones() async {
        var saved: [WeightUnit] = []
        let phone = defaults(.kg)
        await WeightUnitSync(api: WeightUnitAPI(load: { nil }, save: { saved.append($0) }), defaults: phone).pull()
        #expect(saved == [.kg])
        #expect(phone.string(forKey: WeightUnit.storageKey) == "kg")
    }

    @Test func offlineLeavesThePhoneAlone() async {
        let phone = defaults(.lb)
        await WeightUnitSync(api: WeightUnitAPI(load: { throw Offline() }, save: { _ in }), defaults: phone).pull()
        #expect(phone.string(forKey: WeightUnit.storageKey) == "lb")
    }

    @Test func aProfileChangeIsSaved() async {
        var saved: [WeightUnit] = []
        await WeightUnitSync(api: WeightUnitAPI(load: { nil }, save: { saved.append($0) })).push(.kg)
        #expect(saved == [.kg])
    }
}
