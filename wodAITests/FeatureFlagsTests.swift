//
//  FeatureFlagsTests.swift
//  wodAITests
//
//  Per-athlete features from the server: off until read, and kept when a
//  later read fails.
//

import Foundation
import Testing
import WodAiAPI
@testable import wodAI

@MainActor
struct FeatureFlagsTests {
    private struct Offline: Error {}

    @Test func everythingIsOffUntilRead() {
        #expect(FeatureFlags(api: .off).training == false)
    }

    @Test func trainingFollowsTheServer() async {
        var server: Set<WodAiAPI.Feature> = [.training]
        let flags = FeatureFlags(api: FeatureFlagsAPI(load: { server }))
        await flags.refresh()
        #expect(flags.training)

        server = []
        await flags.refresh()
        #expect(flags.training == false)
    }

    @Test func aFailedReadKeepsWhatWasKnown() async {
        var fails = false
        let flags = FeatureFlags(api: FeatureFlagsAPI(load: {
            if fails { throw Offline() }
            return [.training]
        }))
        await flags.refresh()
        fails = true
        await flags.refresh()
        #expect(flags.training)
    }
}
