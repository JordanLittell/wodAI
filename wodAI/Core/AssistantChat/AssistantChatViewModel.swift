//
//  AssistantChatViewModel.swift
//  wodAI
//
//  Drives the trainer chat: shows a greeting at once, swaps in the server's
//  (assistantGreeting) when it arrives, and hands tapped client actions
//  (scanner, Create sheet) to the Workout page. A reply chip or typed text
//  runs a turn (assistantTurn): the reply streams into the transcript, and
//  an action the trainer ends on goes to the page through `onAction`.
//  Each chat has its own id, sent with every turn and ended on close
//  (endConversation), so the server can keep what was said for coach memory.
//

import UIKit
import Apollo
import WodAiAPI

/// Streams a workout preview (workoutPreview); swapped out in tests.
typealias WorkoutPreviewRunner = (WorkoutPreviewRequest) -> AsyncThrowingStream<GenerationEvent, Error>
/// Saves a previewed draft (acceptWorkoutDraft) and returns the saved session.
typealias WorkoutDraftAcceptor = (String) async throws -> AssistantSession

/// The server's opening message, Apollo-free.
struct ChatGreeting: Equatable {
    let text: String
    let suggestions: [ChatSuggestion]
}

@MainActor
final class AssistantChatViewModel: ObservableObject {
    @Published private(set) var transcript: ChatTranscript
    @Published var draft = ""

    /// A tapped suggestion the app runs outside the chat (`.openWhiteboardScanner`,
    /// `.openCreateSheet`). The Workout page closes the chat and runs it.
    var onClientAction: (ChatSuggestion) -> Void = { _ in }
    /// What the trainer asked the app to run (write a session, plan the
    /// week, open the scanner), handed over once the turn ends. The Workout
    /// page runs it through its existing flows.
    var onAction: (AssistantTurnAction) -> Void = { _ in }
    /// A preview the athlete accepted, as saved. The Workout page closes the
    /// chat and shows it on its day.
    var onPreviewAccepted: (AssistantSession) -> Void = { _ in }

    /// Each preview message's blocks, by message id, as they stream in.
    @Published private(set) var previewSessions: [UUID: AssistantSession] = [:]
    /// Bumped by "Change something", so the view focuses the message field.
    @Published private(set) var changeRequest = 0

    /// This chat's id: a new one each time the chat opens (a new view model).
    let conversationId: String

    private let loadGreeting: () async throws -> ChatGreeting
    private let runTurn: AssistantTurnRunner
    private let runPreview: WorkoutPreviewRunner
    private let acceptDraft: WorkoutDraftAcceptor
    /// Tells the server the chat closed; swapped out in tests.
    private let endConversation: (String) async -> Void
    private let defaults: UserDefaults
    /// Sends product events (PostHog); swapped out in tests.
    private let track: (AnalyticsEvent) -> Void
    /// Turns sent in this chat, for analytics.
    private var turnCount = 0
    /// Whether the Workout page ran something this chat ended on.
    private var handedOff = false
    private var recordedClose = false
    private var ended = false
    /// The turn in flight. Nonisolated so `deinit` can cancel it; only
    /// touched on the main actor otherwise.
    nonisolated(unsafe) private var turnTask: Task<Void, Never>?
    /// The preview streaming in, or the accept in flight; same rules.
    nonisolated(unsafe) private var previewTask: Task<Void, Never>?

    /// Shown when a turn fails without a message for the athlete. Mirrors the
    /// backend's.
    static let genericFailure = "I couldn't answer just now. Please try again."
    /// Shown when the chat closes while the trainer is still answering.
    static let interruptedReply = "I didn't get to finish that reply."

    /// The last greeting the server sent, so the next chat opens with the
    /// athlete's name before the network answers.
    static let lastGreetingKey = "assistant.lastGreeting"

    init(
        loadGreeting: @escaping () async throws -> ChatGreeting = AssistantChatViewModel.fetchGreeting,
        runTurn: @escaping AssistantTurnRunner = { AssistantTurnStream().events(for: $0) },
        runPreview: @escaping WorkoutPreviewRunner = { WorkoutGenerationStream().previewEvents($0) },
        acceptDraft: @escaping WorkoutDraftAcceptor = AssistantChatViewModel.sendAcceptDraft,
        endConversation: @escaping (String) async -> Void = AssistantChatViewModel.sendEndConversation,
        defaults: UserDefaults = .standard,
        track: @escaping (AnalyticsEvent) -> Void = AnalyticsService.capture,
        conversationId: String = UUID().uuidString
    ) {
        self.conversationId = conversationId
        self.loadGreeting = loadGreeting
        self.runTurn = runTurn
        self.runPreview = runPreview
        self.acceptDraft = acceptDraft
        self.endConversation = endConversation
        self.defaults = defaults
        self.track = track
        var transcript = ChatTranscript.bundled(firstName: nil)
        if let last = defaults.string(forKey: Self.lastGreetingKey) {
            transcript.replaceGreeting(text: last, suggestions: transcript.messages[0].suggestions)
        }
        self.transcript = transcript
    }

    deinit {
        turnTask?.cancel()
        previewTask?.cancel()
    }

    var canType: Bool { true }

    /// The send button is live when there's text and the trainer isn't
    /// answering.
    var canSendDraft: Bool {
        transcript.canSend && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func load() async {
        do {
            let greeting = try await loadGreeting()
            defaults.set(greeting.text, forKey: Self.lastGreetingKey)
            transcript.replaceGreeting(text: greeting.text, suggestions: greeting.suggestions)
        } catch {
            // The bundled greeting stays; the error is already reported.
        }
    }

    func tap(_ suggestion: ChatSuggestion) {
        guard let tapped = transcript.tap(suggestion.id) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        track(.assistantOptionTapped(option: tapped.id, flow: transcript.flow))
        switch tapped.action {
        case .openWhiteboardScanner, .openCreateSheet:
            onClientAction(tapped)
        case .reply:
            startTurn()
        case .pickDays, .pickDuration, .unsupported:
            break // widgets answer through `answer`
        }
    }

    /// A widget's answer (a day picker's days, …), sent as the athlete's
    /// message. `option` names the widget for analytics.
    func answer(_ option: String, _ text: String) {
        guard transcript.send(text) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        track(.assistantOptionTapped(option: option, flow: transcript.flow))
        startTurn()
    }

    /// The days picked in a Program My Week day picker, sent as the athlete's
    /// reply.
    func pickDays(_ dates: [String]) {
        guard !dates.isEmpty else { return }
        answer("pick_days", ChatTranscript.pickedDaysMessage(dates))
    }

    func send() {
        guard transcript.send(draft) else { return }
        draft = ""
        startTurn()
    }

    /// Asks again after a failed turn, with the same transcript.
    func retry() {
        guard transcript.retry() else { return }
        startTurn(isRetry: true)
    }

    /// Stops the turn in flight (the chat closed). What streamed so far stays,
    /// followed by an error the athlete can retry from.
    func cancelTurn() {
        cancelPreview()
        guard let task = turnTask else { return }
        task.cancel()
        turnTask = nil
        transcript.failTrainerReply(Self.interruptedReply)
    }

    // MARK: Analytics

    /// A button beside the message field was tapped (the whiteboard camera).
    func recordAccessoryTapped(_ id: String) {
        UISelectionFeedbackGenerator().selectionChanged()
        track(.assistantOptionTapped(option: id, flow: transcript.flow))
    }

    func recordOpen() {
        track(.assistantOpened)
    }

    /// The Workout page ran what the chat ended on (`action`: the event's
    /// action name). Called by the page, so a refused one isn't counted.
    func recordHandOff(_ action: String) {
        handedOff = true
        track(.assistantFlowCompleted(flow: transcript.flow, action: action))
    }

    /// How far the chat got, once, when it closes.
    func recordClose() {
        guard !recordedClose else { return }
        recordedClose = true
        let stage: String
        if handedOff {
            stage = "handed_off"
        } else if transcript.messages.last?.isError == true {
            stage = "error"
        } else if transcript.messages.count > 1 || transcript.messages.first?.answered == true {
            stage = "chatting"
        } else {
            stage = "greeting"
        }
        track(.assistantClosed(flow: transcript.flow, stage: stage, turns: turnCount))
    }

    /// Tells the server the chat closed, once, and only if a turn was sent
    /// (the server stores a chat from its first turn). Never waited on.
    func end() {
        guard !ended, turnCount > 0 else { return }
        ended = true
        let id = conversationId
        Task { [endConversation] in await endConversation(id) }
    }

    // MARK: Turns

    /// Runs one turn for the transcript as it stands (the athlete's message
    /// is already in it).
    private func startTurn(isRetry: Bool = false) {
        turnTask?.cancel()
        turnCount += 1
        track(.assistantTurn(flow: transcript.flow, number: turnCount, isRetry: isRetry))
        let events = runTurn(AssistantTurnRequest(transcript: transcript, conversationId: conversationId))
        turnTask = Task { [weak self] in
            // The trainer may end on an action; it's handed over only once
            // the turn completes, so a failed turn never runs one.
            var action: AssistantTurnAction?
            do {
                for try await event in events {
                    guard let self, !Task.isCancelled else { return }
                    switch event {
                    case let .text(delta):
                        self.transcript.appendTrainerText(delta)
                    case let .suggestions(suggestions, allowCustomAnswer):
                        self.transcript.setTrainerSuggestions(suggestions, allowCustomAnswer: allowCustomAnswer)
                    case let .action(next) where next.isSupported:
                        action = next
                        if !self.replyHasText { self.transcript.appendTrainerText(Self.note(for: next.kind)) }
                    case .action:
                        break
                    case let .complete(text):
                        self.transcript.finishTrainerReply(text: text)
                    }
                }
                guard let self, !Task.isCancelled else { return }
                // A stream that ends without `complete` still ends the turn.
                self.transcript.finishTrainerReply()
                self.turnTask = nil
                if let action { self.run(action) }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.turnTask = nil
                self.track(.assistantFlowFailed(flow: self.transcript.flow, reason: Self.failureReason(error)))
                self.transcript.failTrainerReply(Self.message(for: error))
            }
        }
    }

    /// For analytics: what kind of failure ended a turn.
    static func failureReason(_ error: Error) -> String {
        switch error {
        case WorkoutGenerationError.server: return "server"
        case WorkoutGenerationError.stalled: return "stalled"
        default: return "network"
        }
    }

    /// Whether this turn's reply has any text yet.
    private var replyHasText: Bool {
        guard transcript.isAwaitingTrainer, let last = transcript.messages.last else { return false }
        return last.author == .trainer && !last.text.isEmpty
    }

    /// A line for an action the trainer ended on without saying anything.
    static func note(for kind: AssistantTurnAction.Kind) -> String {
        switch kind {
        case .generateSession: return "On it, writing your workout now."
        case .planWeek: return "On it, planning your week now."
        case .openWhiteboardScanner: return "Opening the scanner."
        case .reviseSession: return "On it, changing that now."
        case .acceptSession: return "Saving it to your Workout page."
        case .unsupported: return ""
        }
    }

    /// The server's own message when it sent one (GenerationFailed is
    /// written for the athlete); otherwise a generic one. Transport and
    /// GraphQL errors are already reported by the stream; in-band failures
    /// and stalls are reported here.
    private static func message(for error: Error) -> String {
        switch error {
        case let WorkoutGenerationError.server(message):
            TelemetryService.captureMessage("assistant.turn_failed", level: .warning, tags: ["reason": "server"])
            return message.isEmpty ? genericFailure : message
        case WorkoutGenerationError.stalled:
            TelemetryService.captureMessage("assistant.turn_failed", level: .warning, tags: ["reason": "stalled"])
            return genericFailure
        default:
            return genericFailure
        }
    }

    // MARK: Workout preview

    /// What the trainer ended a turn on. A session is previewed in the chat,
    /// revised or accepted here; anything else goes to the Workout page.
    private func run(_ action: AssistantTurnAction) {
        switch action.kind {
        case .generateSession:
            guard let request = action.request, !request.isEmpty else { return }
            startPreview(WorkoutPreviewRequest(request: request, scheduledDate: action.scheduledDate, conversationId: conversationId), revision: 0)
        case .reviseSession:
            guard let feedback = action.request, !feedback.isEmpty else { return }
            guard let current = transcript.currentPreview, let draftId = current.preview?.draftId, let revision = current.preview?.revision else {
                say(Self.noPreview)
                return
            }
            startPreview(WorkoutPreviewRequest(reviseDraftId: draftId, feedback: feedback), revision: revision + 1)
        case .acceptSession:
            accept()
        case .planWeek, .openWhiteboardScanner, .unsupported:
            onAction(action)
        }
    }

    /// When the coach acts on a preview there isn't (it was never shown).
    static let noPreview = "I don't have a preview to work from. Ask me to write today's workout again."
    /// When a preview's stream ends without its draft.
    static let previewStoppedEarly = "That preview stopped partway. Please try again."

    private func startPreview(_ request: WorkoutPreviewRequest, revision: Int) {
        guard let id = transcript.startPreview(revision: revision) else { return }
        let events = runPreview(request)
        previewTask = Task { [weak self] in
            var progress = GenerationProgress()
            do {
                for try await event in events {
                    guard let self, !Task.isCancelled else { return }
                    progress.apply(event)
                    if let session = progress.session { self.previewSessions[id] = session }
                }
                guard let self, !Task.isCancelled else { return }
                self.previewTask = nil
                guard let draft = progress.draft else {
                    self.failPreview(id, Self.previewStoppedEarly)
                    return
                }
                self.transcript.finishPreview(id, draftId: draft.id, revision: draft.revision, message: draft.message)
                self.track(.assistantPreviewShown(flow: self.transcript.flow, revision: draft.revision))
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.previewTask = nil
                self.track(.assistantFlowFailed(flow: self.transcript.flow, reason: Self.failureReason(error)))
                self.failPreview(id, Self.message(for: error))
            }
        }
    }

    private func failPreview(_ id: UUID, _ message: String) {
        previewSessions[id] = nil
        transcript.failPreview(id, message: message)
    }

    /// Stops a preview streaming in (the chat closed); it's dropped.
    private func cancelPreview() {
        guard let task = previewTask else { return }
        task.cancel()
        previewTask = nil
        if let streaming = transcript.messages.last(where: { $0.preview?.state == .streaming }) {
            failPreview(streaming.id, Self.interruptedReply)
        }
    }

    /// Saves the current preview (the Accept button, or the coach's
    /// accept_workout). Once saved, the Workout page takes over.
    func accept() {
        let revision = transcript.currentPreview?.preview?.revision ?? 0
        guard let draftId = transcript.beginAccepting() else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        previewTask = Task { [weak self, acceptDraft] in
            do {
                let session = try await acceptDraft(draftId)
                guard let self, !Task.isCancelled else { return }
                self.previewTask = nil
                self.track(.assistantPreviewAccepted(flow: self.transcript.flow, revision: revision))
                self.onPreviewAccepted(session)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.previewTask = nil
                self.transcript.acceptFailed(Self.message(for: error))
            }
        }
    }

    /// "Change something": the athlete types what to change, as an ordinary
    /// message to the coach.
    func askForChanges() {
        changeRequest += 1
    }

    /// Posts a note from the trainer, e.g. why a tapped option can't run yet.
    func say(_ text: String) {
        transcript.appendTrainerNote(text)
    }

    // MARK: Network

    nonisolated static func fetchGreeting() async throws -> ChatGreeting {
        let data: AssistantGreetingQuery.Data = try await withCheckedThrowingContinuation { continuation in
            Network.shared.client.fetch(query: AssistantGreetingQuery(), cachePolicy: .fetchIgnoringCacheCompletely) { result in
                switch result {
                case let .success(graphQLResult):
                    if let errors = graphQLResult.errors, !errors.isEmpty {
                        let messages = errors.compactMap(\.message).joined(separator: "; ")
                        TelemetryService.captureGraphQLErrors(messages: messages, operation: "AssistantGreeting")
                        continuation.resume(throwing: GreetingError.server(messages))
                    } else if let data = graphQLResult.data {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: GreetingError.server("No data"))
                    }
                case let .failure(error):
                    TelemetryService.captureError(error, tags: ["operation": "AssistantGreeting"])
                    continuation.resume(throwing: error)
                }
            }
        }
        let greeting = data.assistantGreeting
        return ChatGreeting(
            text: greeting.text,
            suggestions: greeting.suggestions.map {
                ChatSuggestion(id: $0.id, label: $0.label, action: .init(serverValue: $0.action.rawValue, payload: $0.payload), payload: $0.payload)
            }
        )
    }

    /// Reports the close; a failure is only logged, since the server also
    /// treats a chat as over once it goes quiet.
    nonisolated static func sendEndConversation(_ id: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            Network.shared.client.perform(mutation: EndConversationMutation(id: id)) { result in
                switch result {
                case let .success(graphQLResult):
                    if let errors = graphQLResult.errors, !errors.isEmpty {
                        TelemetryService.captureGraphQLErrors(messages: errors.compactMap(\.message).joined(separator: "; "), operation: "EndConversation")
                    }
                case let .failure(error):
                    TelemetryService.captureError(error, tags: ["operation": "EndConversation"])
                }
                continuation.resume()
            }
        }
    }

    enum GreetingError: Error {
        case server(String)
    }

    /// Saves a draft; a refusal (expired, replaced) carries the server's
    /// message for the athlete as `WorkoutGenerationError.server`.
    nonisolated static func sendAcceptDraft(_ id: String) async throws -> AssistantSession {
        let data: AcceptWorkoutDraftMutation.Data = try await withCheckedThrowingContinuation { continuation in
            Network.shared.client.perform(mutation: AcceptWorkoutDraftMutation(id: id)) { result in
                switch result {
                case let .success(graphQLResult):
                    if let errors = graphQLResult.errors, !errors.isEmpty {
                        let messages = errors.compactMap(\.message).joined(separator: "; ")
                        TelemetryService.captureGraphQLErrors(messages: messages, operation: "AcceptWorkoutDraft")
                        continuation.resume(throwing: WorkoutGenerationError.server(messages))
                    } else if let data = graphQLResult.data {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: WorkoutGenerationError.server(""))
                    }
                case let .failure(error):
                    TelemetryService.captureError(error, tags: ["operation": "AcceptWorkoutDraft"])
                    continuation.resume(throwing: error)
                }
            }
        }
        return AssistantViewModel.session(from: data.acceptWorkoutDraft.fragments.sessionDetails)
    }
}
