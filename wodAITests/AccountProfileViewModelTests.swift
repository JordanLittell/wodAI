//
//  AccountProfileViewModelTests.swift
//  wodAITests
//
//  The profile sheet's save: what the server returns replaces the form only
//  when the athlete hasn't kept typing while it was saving.
//

import Foundation
import Testing
@testable import wodAI

/// Holds the save's response until `open()`.
@MainActor
private final class SaveGate {
    private var continuation: CheckedContinuation<Void, Never>?
    var waiting: Bool { continuation != nil }

    func wait() async {
        await withCheckedContinuation { continuation = $0 }
    }

    func open() {
        continuation?.resume()
        continuation = nil
    }
}

private func settle(until condition: () -> Bool) async {
    for _ in 0..<1000 where !condition() { await Task.yield() }
}

@MainActor
struct AccountProfileViewModelTests {
    private let stored = AccountProfile(firstName: "Ada", lastName: "Lovelace", username: "ada", email: "ada@example.com")

    private func makeModel(gate: SaveGate) -> AccountProfileViewModel {
        AccountProfileViewModel(api: AccountProfileAPI(
            load: { stored },
            save: { profile in
                await gate.wait()
                return profile
            },
            deleteAccount: { _ in },
            requestAppleCode: { .unavailable }
        ))
    }

    @Test func aSaveTakesTheServersValues() async {
        let gate = SaveGate()
        let model = makeModel(gate: gate)
        await model.load()
        model.draft.firstName = "  Augusta "
        let save = Task { await model.save() }
        await settle { gate.waiting }
        gate.open()
        await save.value
        #expect(model.draft.firstName == "Augusta")
        #expect(model.didSave)
        #expect(!model.hasChanges)
    }

    @Test func editsTypedWhileSavingAreKept() async {
        let gate = SaveGate()
        let model = makeModel(gate: gate)
        await model.load()
        model.draft.firstName = "Augusta"
        let save = Task { await model.save() }
        await settle { gate.waiting }
        model.draft.lastName = "King"
        gate.open()
        await save.value
        #expect(model.draft.firstName == "Augusta")
        #expect(model.draft.lastName == "King")
        #expect(!model.didSave)
        // The newer edit is still unsaved, so Save stays available.
        #expect(model.hasChanges)
        #expect(model.canSave)
    }
}
