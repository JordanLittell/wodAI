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
        let phone = defaults(.kg)
        let sync = WeightUnitSync(api: WeightUnitAPI(load: { nil }, save: { saved.append($0) }), defaults: phone)
        await sync.push(.kg)
        #expect(saved == [.kg])
        #expect(sync.pending == nil)
    }

    @Test func aChoiceMadeOfflineIsRetriedNotOverwritten() async {
        var online = false
        var saved: [WeightUnit] = []
        let phone = defaults(.kg) // switched from lb to kg on the profile
        let sync = WeightUnitSync(api: WeightUnitAPI(
            load: { .lb }, // the account still says lb
            save: { unit in
                guard online else { throw Offline() }
                saved.append(unit)
            }
        ), defaults: phone)
        await sync.push(.kg)
        #expect(sync.pending == .kg)

        online = true
        await sync.pull()
        #expect(saved == [.kg])
        #expect(phone.string(forKey: WeightUnit.storageKey) == "kg")
        #expect(sync.pending == nil)
    }

    @Test func aReadThatReturnsAfterAChangeIsIgnored() async {
        let phone = defaults(.lb)
        let sync = WeightUnitSync(api: WeightUnitAPI(
            load: {
                // The athlete picks kg while the read is out.
                phone.set(WeightUnit.kg.rawValue, forKey: WeightUnit.storageKey)
                return .lb
            },
            save: { _ in }
        ), defaults: phone)
        await sync.pull()
        #expect(phone.string(forKey: WeightUnit.storageKey) == "kg")
    }
}
