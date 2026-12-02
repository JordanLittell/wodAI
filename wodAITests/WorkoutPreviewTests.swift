//
//  WorkoutPreviewTests.swift
//  wodAITests
//
//  The coach chat's workout preview: the transcript's preview states, the
//  subscription's mapping, and the view model previewing, revising and
//  accepting a session with fakes in place of the network.
//

import Foundation
import Testing
import WodAiAPI
@testable import wodAI

struct WorkoutPreviewTranscriptTests {
    private func chatWithPreview() -> (ChatTranscript, UUID) {
        var chat = ChatTranscript.bundled(firstName: nil)
        let id = chat.startPreview(revision: 0)!
        chat.finishPreview(id, draftId: "d1", revision: 0, message: "Here's your workout preview. A. Back Squat")
        return (chat, id)
    }

    @Test func aStreamingPreviewBlocksSendingAndIsntSent() {
        var chat = ChatTranscript.bundled(firstName: nil)
        let id = chat.startPreview(revision: 0)
        #expect(id != nil)
        #expect(!chat.canSend)
        let second = chat.startPreview(revision: 1)
        #expect(second == nil)
        #expect(chat.turnMessages.count == 1) // the greeting only
        #expect(chat.currentPreview == nil)
    }

    @Test func aWholePreviewIsCurrentAndItsMessageGoesToTheCoach() {
        let (chat, id) = chatWithPreview()
        #expect(chat.canSend)
        #expect(chat.currentPreview?.id == id)
        #expect(chat.currentPreview?.preview?.draftId == "d1")
        #expect(chat.turnMessages.last?.text == "Here's your workout preview. A. Back Squat")
    }

    @Test func aRevisionSupersedesThePreviousPreview() {
        var (chat, first) = chatWithPreview()
        let sent = chat.send("make A lighter")
        #expect(sent)
        chat.finishTrainerReply(text: "Lightening A.")
        let second = chat.startPreview(revision: 1)!
        // Until the revision is whole, the first stays as it was.
        #expect(chat.messages.first { $0.id == first }?.preview?.draftId == "d1")
        chat.finishPreview(second, draftId: "d2", revision: 1, message: "Here's your workout preview. A. Back Squat, lighter")

        let old = chat.messages.first { $0.id == first }!
        #expect(old.preview?.state == .superseded)
        #expect(old.text == ChatTranscript.supersededPreviewText)
        #expect(chat.currentPreview?.id == second)
        #expect(chat.turnMessages.filter { $0.text.hasPrefix("Here's your workout preview.") }.count == 1)
    }

    @Test func aFailedRevisionLeavesThePreviousPreviewCurrent() {
        var (chat, first) = chatWithPreview()
        let second = chat.startPreview(revision: 1)!
        chat.failPreview(second, message: "That preview stopped partway.")
        #expect(chat.messages.allSatisfy { $0.id != second })
        #expect(chat.currentPreview?.id == first)
        #expect(chat.messages.last?.text == "That preview stopped partway.")
        #expect(chat.canSend)
    }

    @Test func acceptingTakesTheCurrentDraftOnceAndCanBeTriedAgain() {
        var (chat, _) = chatWithPreview()
        let first = chat.beginAccepting()
        #expect(first == "d1")
        #expect(!chat.canSend)
        let again = chat.beginAccepting()
        #expect(again == nil)

        chat.acceptFailed("That preview has expired.")
        #expect(chat.canSend)
        #expect(chat.currentPreview?.preview?.draftId == "d1")
        #expect(chat.messages.last?.text == "That preview has expired.")
        let retried = chat.beginAccepting()
        #expect(retried == "d1")
    }

    @Test func thereIsNothingToAcceptWithoutAPreview() {
        var chat = ChatTranscript.bundled(firstName: nil)
        let draft = chat.beginAccepting()
        #expect(draft == nil)
    }
}

struct WorkoutPreviewMappingTests {
    @Test func thePreviewsDraftEndsTheStream() throws {
        let event = try WorkoutPreviewSubscription.Data.WorkoutPreview(data: [
            "__typename": "GenerationPreview",
            "draft": ["__typename": "WorkoutDraft", "id": "d1", "revision": 2, "message": "Here's your workout preview."] as [String: AnyHashable],
        ])
        guard case let .preview(draft)? = WorkoutGenerationStream.event(from: event) else {
            Issue.record("expected a preview")
            return
        }
        #expect(draft == WorkoutDraftPreview(id: "d1", revision: 2, message: "Here's your workout preview."))
    }

    @Test func revisingAndAcceptingAreActionsTheChatKnows() {
        #expect(AssistantTurnAction.Kind(serverValue: "REVISE_SESSION") == .reviseSession)
        #expect(AssistantTurnAction.Kind(serverValue: "ACCEPT_SESSION") == .acceptSession)
    }

    @Test func progressKeepsTheStreamedBlocksWithTheDraft() {
        var progress = GenerationProgress()
        progress.apply(.session(name: "Leg Day", description: "Squats.", stimulus: ""))
        progress.apply(.strengthBlock(order: 0, name: "Back Squat", instructions: ""))
        progress.apply(.preview(WorkoutDraftPreview(id: "d1", revision: 0, message: "m")))
        #expect(progress.draft?.id == "d1")
        #expect(!progress.isComplete)
        #expect(progress.session?.blocks.map(\.letter) == ["A"])
    }
}

/// Hands out a preview stream per request and lets the test feed it.
private final class FakePreviews: @unchecked Sendable {
    typealias Continuation = AsyncThrowingStream<GenerationEvent, Error>.Continuation
    private let lock = NSLock()
    private var _requests: [WorkoutPreviewRequest] = []
    private var _continuations: [Continuation] = []

    var requests: [WorkoutPreviewRequest] { lock.withLock { _requests } }
    var current: Continuation? { lock.withLock { _continuations.last } }

    func run(_ request: WorkoutPreviewRequest) -> AsyncThrowingStream<GenerationEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<GenerationEvent, Error>.makeStream()
        lock.withLock {
            _requests.append(request)
            _continuations.append(continuation)
        }
        return stream
    }
}

/// One scripted turn: the trainer's reply and the action it ends on.
private func turn(_ text: String, _ action: AssistantTurnAction) -> AssistantTurnRunner {
    { _ in
        AsyncThrowingStream { continuation in
            continuation.yield(.text(text))
            continuation.yield(.action(action))
            continuation.yield(.complete(text))
            continuation.finish()
        }
    }
}

@MainActor
final class Turns {
    var next: [AssistantTurnRunner] = []
    func run(_ request: AssistantTurnRequest) -> AsyncThrowingStream<AssistantTurnEvent, Error> {
        next.isEmpty ? AsyncThrowingStream { $0.finish() } : next.removeFirst()(request)
    }
}

@MainActor
struct WorkoutPreviewViewModelTests {
    private let today = ChatSuggestion(id: "write_today", label: "Write Workout for Today", action: .reply)
    private let saved = AssistantSession(id: "w1", name: "Leg Day", description: "", stimulus: nil, coaching: nil, scheduledDate: nil, blocks: [])

    private func viewModel(
        _ turns: Turns,
        _ previews: FakePreviews,
        accept: @escaping WorkoutDraftAcceptor = { _ in throw WorkoutGenerationError.server("") },
        events: @escaping (AnalyticsEvent) -> Void = { _ in }
    ) -> AssistantChatViewModel {
        AssistantChatViewModel(
            loadGreeting: { ChatGreeting(text: "Hey", suggestions: []) },
            runTurn: { request in MainActor.assumeIsolated { turns.run(request) } },
            runPreview: previews.run,
            acceptDraft: accept,
            endConversation: { _ in },
            defaults: UserDefaults(suiteName: "WorkoutPreviewTests-\(UUID().uuidString)")!,
            track: events,
            conversationId: "chat-1"
        )
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Runs the write_workout turn and streams a whole first preview.
    private func previewed(_ turns: Turns, _ previews: FakePreviews, _ viewModel: AssistantChatViewModel) async {
        turns.next = [turn("Building a leg day.", AssistantTurnAction(kind: .generateSession, request: "legs, 45 minutes", scheduledDate: "2026-11-22"))]
        viewModel.tap(today)
        await waitUntil { previews.current != nil }
        previews.current?.yield(.session(name: "Leg Day", description: "Squats.", stimulus: ""))
        previews.current?.yield(.strengthBlock(order: 0, name: "Back Squat", instructions: ""))
        previews.current?.yield(.preview(WorkoutDraftPreview(id: "d1", revision: 0, message: "Here's your workout preview. A. Back Squat")))
        previews.current?.finish()
        await waitUntil { viewModel.transcript.currentPreview != nil }
    }

    @Test func writingAWorkoutPreviewsItInTheChat() async {
        let turns = Turns(), previews = FakePreviews()
        var events: [AnalyticsEvent] = []
        let viewModel = viewModel(turns, previews, events: { events.append($0) })
        var handed: [AssistantTurnAction] = []
        viewModel.onAction = { handed.append($0) }
        await previewed(turns, previews, viewModel)

        #expect(handed.isEmpty)
        #expect(previews.requests == [WorkoutPreviewRequest(request: "legs, 45 minutes", scheduledDate: "2026-11-22", conversationId: "chat-1")])
        let preview = viewModel.transcript.currentPreview!
        #expect(viewModel.previewSessions[preview.id]?.blocks.map(\.label) == ["Back Squat"])
        #expect(preview.text == "Here's your workout preview. A. Back Squat")
        #expect(events.contains(.assistantPreviewShown(flow: "write_today", revision: 0)))
    }

    @Test func feedbackGoesToTheCoachAndItsRevisionUsesTheCurrentDraft() async {
        let turns = Turns(), previews = FakePreviews()
        let viewModel = viewModel(turns, previews)
        await previewed(turns, previews, viewModel)

        turns.next = [turn("Lightening A.", AssistantTurnAction(kind: .reviseSession, request: "A: lighter, RPE 7"))]
        viewModel.draft = "make A lighter"
        viewModel.send()
        await waitUntil { previews.requests.count == 2 }
        #expect(previews.requests[1] == WorkoutPreviewRequest(reviseDraftId: "d1", feedback: "A: lighter, RPE 7"))

        previews.current?.yield(.session(name: "Leg Day", description: "", stimulus: ""))
        previews.current?.yield(.preview(WorkoutDraftPreview(id: "d2", revision: 1, message: "Here's your workout preview. A. lighter")))
        previews.current?.finish()
        await waitUntil { viewModel.transcript.currentPreview?.preview?.draftId == "d2" }
        #expect(viewModel.transcript.currentPreview?.preview?.revision == 1)
        #expect(viewModel.transcript.messages.contains { $0.preview?.state == .superseded })
    }

    @Test func acceptingSavesTheDraftAndHandsTheSessionToThePage() async {
        let turns = Turns(), previews = FakePreviews()
        var accepted: [String] = []
        var events: [AnalyticsEvent] = []
        let viewModel = viewModel(turns, previews, accept: { [saved] id in accepted.append(id); return saved }, events: { events.append($0) })
        var shown: [String] = []
        viewModel.onPreviewAccepted = { shown.append($0.id) }
        await previewed(turns, previews, viewModel)

        viewModel.accept()
        await waitUntil { !shown.isEmpty }
        #expect(accepted == ["d1"])
        #expect(shown == ["w1"])
        #expect(events.contains(.assistantPreviewAccepted(flow: "write_today", revision: 0)))
    }

    @Test func theCoachCanAcceptForTheAthlete() async {
        let turns = Turns(), previews = FakePreviews()
        let viewModel = viewModel(turns, previews, accept: { [saved] _ in saved })
        var shown: [String] = []
        viewModel.onPreviewAccepted = { shown.append($0.id) }
        await previewed(turns, previews, viewModel)

        turns.next = [turn("Saving it.", AssistantTurnAction(kind: .acceptSession))]
        viewModel.draft = "looks good"
        viewModel.send()
        await waitUntil { !shown.isEmpty }
        #expect(shown == ["w1"])
    }

    @Test func aRefusedAcceptSaysWhyAndCanBeTriedAgain() async {
        let turns = Turns(), previews = FakePreviews()
        let viewModel = viewModel(turns, previews, accept: { _ in throw WorkoutGenerationError.server("That preview has expired.") })
        await previewed(turns, previews, viewModel)

        viewModel.accept()
        await waitUntil { viewModel.transcript.messages.last?.text == "That preview has expired." }
        #expect(viewModel.transcript.canSend)
        #expect(viewModel.transcript.currentPreview?.preview?.draftId == "d1")
    }

    @Test func aFailedPreviewSaysWhy() async {
        let turns = Turns(), previews = FakePreviews()
        let viewModel = viewModel(turns, previews)
        turns.next = [turn("Building it.", AssistantTurnAction(kind: .generateSession, request: "legs"))]
        viewModel.tap(today)
        await waitUntil { previews.current != nil }
        previews.current?.yield(.session(name: "Leg Day", description: "", stimulus: ""))
        previews.current?.finish(throwing: WorkoutGenerationError.server("Unable to generate workout at this time."))
        await waitUntil { viewModel.transcript.messages.last?.text == "Unable to generate workout at this time." }
        #expect(viewModel.transcript.currentPreview == nil)
        #expect(viewModel.previewSessions.isEmpty)
        #expect(viewModel.transcript.canSend)
    }

    @Test func aRevisionWithoutAPreviewIsExplained() async {
        let turns = Turns(), previews = FakePreviews()
        let viewModel = viewModel(turns, previews)
        turns.next = [turn("Changing it.", AssistantTurnAction(kind: .reviseSession, request: "lighter"))]
        viewModel.tap(today)
        await waitUntil { viewModel.transcript.messages.last?.text == AssistantChatViewModel.noPreview }
        #expect(previews.requests.isEmpty)
    }
}

struct StreamedStrengthBlockTests {
    // SwiftUI redraws SessionBlockView only when its block compares unequal,
    // so a block whose sets streamed in after it appeared must differ from
    // the empty one it replaces (the preview drew strength blocks blank).
    @Test func aBlockWithItsSetsIsNotEqualToTheEmptyOne() {
        let empty = StrengthWorkout(id: 0, name: "Back Squat", instructions: "Build to a heavy 5", components: [])
        var filled = empty
        filled.components.append(StrengthComponent(order: 0, reps: 5, weight: 225, rpe: nil, exercise: ExerciseName(name: "Back Squat")))
        #expect(empty != filled)
    }
}
