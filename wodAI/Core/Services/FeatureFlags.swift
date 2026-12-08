//
//  FeatureFlags.swift
//  wodAI
//
//  Features turned on for this athlete on the server (`User.features`), so
//  one athlete can see a screen before everyone does. Read when the signed-in
//  app appears and each time it returns to the foreground. Everything is off
//  until the first read, and a failed read keeps what was last known.
//

import Foundation
import WodAiAPI

struct FeatureFlagsAPI {
    var load: () async throws -> Set<WodAiAPI.Feature>

    static let live = FeatureFlagsAPI(load: {
        let user = try await GraphQLCall.fetch(UserFeaturesQuery(), operation: "UserFeatures").user
        // Values this build doesn't know (a newer server) are left out.
        return Set((user?.features ?? []).compactMap(\.value))
    })

    /// No server (UI tests, previews): everything off.
    static let off = FeatureFlagsAPI(load: { [] })
}

@MainActor
final class FeatureFlags: ObservableObject {
    @Published private(set) var enabled: Set<WodAiAPI.Feature> = []

    /// The weekly plan and the coach chat, under "Training".
    var training: Bool { enabled.contains(.training) }

    private let api: FeatureFlagsAPI

    init(api: FeatureFlagsAPI = .live) {
        self.api = api
    }

    func refresh() async {
        do {
            enabled = try await api.load()
        } catch {
            // Keep the last known flags: a dropped request shouldn't hide a screen.
        }
    }
}
