//
//  UITestMode.swift
//  wodAI
//
//  Launching with `-uiTesting` (wodAIUITests) runs the app without a server:
//  a stand-in athlete is signed in and the Workout page reads fixtures.
//  Debug builds only.
//

#if DEBUG
import UIKit

enum UITestMode {
    static let isActive = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    /// `-uiTestingDestination training` opens on that page instead of the
    /// Workout feed, e.g. for the weekly plan's tests while it's off the menu.
    static var initialDestination: AppDestination? {
        guard isActive else { return nil }
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-uiTestingDestination"),
              arguments.indices.contains(flag + 1) else { return nil }
        switch arguments[flag + 1] {
        case "training": return .training
        case "saved": return .saved
        default: return .workout
        }
    }

    /// Signs in a stand-in athlete, so the app opens on the Workout page,
    /// and turns off animations so the tests don't wait on them.
    static func configure() {
        UIView.setAnimationsEnabled(false)
        AuthState.shared.currentToken = "ui-test"
        // Not `isProvisioned = true`: its sink reads the old value, which
        // would leave a fresh install in onboarding.
        AuthState.shared.completeProvisioning()
    }
}

extension AssistantViewModel {
    /// Weeks within two of this one have a session every day, named by the
    /// week's offset from this one and the day's place in it ("W-1 D3"), so
    /// tests read the same whatever today, the locale's first weekday, or
    /// the time zone. Weeks further out are empty.
    static func uiTesting() -> AssistantViewModel {
        let viewModel = AssistantViewModel()
        let current = viewModel.currentWeek
        viewModel.weekSessions = { week in
            let offset = current.calendar.dateComponents([.weekOfYear], from: current.first, to: week.first).weekOfYear ?? 0
            guard abs(offset) <= 2 else { return [] }
            return week.days.enumerated().map { index, day in
                AssistantSession(
                    id: "ui-test-\(offset)-\(index)",
                    name: "W\(offset) D\(index)",
                    description: "",
                    stimulus: nil,
                    coaching: nil,
                    scheduledDate: day,
                    blocks: []
                )
            }
        }
        viewModel.planStatus = { nil }
        viewModel.deleteWorkout = { _ in }
        viewModel.sessionProgressed = { _, _ in }
        return viewModel
    }
}
extension AssistantChatViewModel {
    /// The bundled greeting and canned replies, without the network: the live API
    /// rejects the stand-in athlete's token, and that signs the app out.
    /// "Write Workout for Today" writes a canned preview ("UI Preview": a
    /// strength block and a metcon), which Accept saves as is.
    static func uiTesting() -> AssistantChatViewModel {
        let bundled = ChatTranscript.bundled(firstName: nil).messages[0]
        return AssistantChatViewModel(
            loadGreeting: { ChatGreeting(text: bundled.text, suggestions: bundled.suggestions) },
            runTurn: { request in
                AsyncThrowingStream { continuation in
                    if request.messages.last?.text == "Write Workout for Today" {
                        continuation.yield(.text("Here's a leg day."))
                        continuation.yield(.action(AssistantTurnAction(kind: .generateSession, request: "legs")))
                        continuation.yield(.complete("Here's a leg day."))
                    } else {
                        continuation.yield(.text("Got it."))
                        continuation.yield(.complete("Got it."))
                    }
                    continuation.finish()
                }
            },
            runPreview: { _ in
                AsyncThrowingStream { continuation in
                    for event in uiTestingPreview { continuation.yield(event) }
                    continuation.yield(.preview(WorkoutDraftPreview(id: "ui-draft", revision: 0, message: "Here's your workout preview.")))
                    continuation.finish()
                }
            },
            acceptDraft: { _ in
                var progress = GenerationProgress()
                uiTestingPreview.forEach { progress.apply($0) }
                var session = progress.session!
                session.id = "ui-accepted"
                return session
            },
            endConversation: { _ in },
            defaults: UserDefaults(suiteName: "ui-testing") ?? .standard
        )
    }

    private static let uiTestingPreview: [GenerationEvent] = [
        .session(name: "UI Preview", description: "Squats, then a short sprint.", stimulus: ""),
        .strengthBlock(order: 0, name: "Back Squat", instructions: ""),
        .strengthSet(order: 0, component: StrengthComponent(order: 0, reps: 5, weight: 225, rpe: 8, exercise: ExerciseName(name: "Back Squat", muscleGroups: [], videoURL: nil))),
        .strengthSet(order: 0, component: StrengthComponent(order: 1, reps: 5, weight: 225, rpe: 8, exercise: ExerciseName(name: "Back Squat", muscleGroups: [], videoURL: nil))),
        .hiitBlock(order: 1, name: "Sprint Finish", workout: WorkoutGenerationStream.draftWorkout(
            name: "Sprint Finish", format: "AMRAP 8", displayText: "AMRAP 8\n10 Burpees\n200m Run", stimulus: "Go hard."
        )),
    ]
}
#endif
