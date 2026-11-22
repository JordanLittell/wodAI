//
//  WorkoutGenerationStream.swift
//  wodAI
//
//  Streams a new session from the backend's `workoutGeneration` subscription,
//  or from `whiteboardImport`, which sends the same events for a photo.
//  The agent writes one block at a time and the server forwards each as soon
//  as it's written, so the Assistant can draw the session piece by piece
//  instead of waiting on the whole plan.
//
//  Two layers, so the part with the logic is testable without Apollo:
//  - `WorkoutGenerationStream` turns the subscription into an
//    `AsyncThrowingStream` of Apollo-free `GenerationEvent`s that always ends:
//    on the saved session, on a failure, or when the server goes quiet.
//  - `GenerationProgress` folds those events into the `AssistantSession` the
//    view already knows how to render.
//

import Foundation
import Apollo
import WodAiAPI

/// One step of a streamed generation, in the order the server sends them:
/// `session`, then each block by `order` (a strength block followed by its
/// sets, or a HIIT block), then `complete`.
enum GenerationEvent {
    case session(name: String, description: String, stimulus: String)
    case strengthBlock(order: Int, name: String, instructions: String)
    /// One set of the strength block with the same `order`.
    case strengthSet(order: Int, component: StrengthComponent)
    case hiitBlock(order: Int, name: String, workout: HIITWorkoutItem)
    /// The session as saved; it replaces everything streamed before it.
    case complete(AssistantSession)
    /// The coach chat's preview (workoutPreview): the session streamed
    /// before it, unsaved, as a draft to accept or revise.
    case preview(WorkoutDraftPreview)
}

/// An unsaved session the coach chat previewed (the backend's WorkoutDraft).
struct WorkoutDraftPreview: Equatable {
    let id: String
    /// 0 for the first preview, then 1, 2… per revision.
    let revision: Int
    /// The trainer message the chat keeps in its transcript, so the coach
    /// knows a preview is showing ("Here's your workout preview. …").
    let message: String
}

/// What a workoutPreview subscription asks for: a first preview (`request`,
/// `scheduledDate`, `conversationId`) or a revision (`reviseDraftId`,
/// `feedback`).
struct WorkoutPreviewRequest: Equatable {
    var request: String? = nil
    var scheduledDate: String? = nil
    var conversationId: String? = nil
    var reviseDraftId: String? = nil
    var feedback: String? = nil
}

enum WorkoutGenerationError: LocalizedError {
    /// The server reported a failure (GenerationFailed or a GraphQL error).
    case server(String)
    /// No event arrived within the stall timeout.
    case stalled

    var errorDescription: String? {
        switch self {
        case let .server(message):
            return message
        case .stalled:
            return "This is taking longer than expected. Please try again."
        }
    }
}

struct WorkoutGenerationStream {
    var client: ApolloClient = Network.shared.client
    /// The longest gap allowed between events. Generous next to the first
    /// event (a few seconds) and the gaps after it (under a second), but it
    /// guarantees the stream ends if the socket hangs: Apollo doesn't surface
    /// the server completing a subscription.
    var stallTimeout: TimeInterval = 45

    /// Subscribing starts generation on the server; ending the stream early
    /// (the consuming task is cancelled or stops iterating) unsubscribes,
    /// which stops it.
    ///
    /// If the socket drops and reconnects mid-stream, Apollo re-subscribes and
    /// the server starts over with a fresh `session` event;
    /// `GenerationProgress` treats that as a restart.
    ///
    /// `request` is what the athlete asked for ("Create with AI"); the
    /// session is saved on `scheduledDate` ("YYYY-MM-DD"), or today.
    func events(request: String? = nil, scheduledDate: String? = nil) -> AsyncThrowingStream<GenerationEvent, Error> {
        run(
            WorkoutGenerationSubscription(
                request: request.map { .some($0) } ?? .none,
                scheduledDate: scheduledDate.map { .some($0) } ?? .none
            ),
            operation: "WorkoutGeneration",
            fallbackMessage: "Unable to generate a workout."
        ) { data in
            let event = data.workoutGeneration
            if let failed = event.asGenerationFailed { return .failed(failed.message) }
            return Self.step(Self.event(from: event))
        }
    }

    /// Reads a whiteboard photo into a session on the server, streamed the
    /// same way as `events()`. HIIT blocks arrive as drafts with no saved id
    /// until `complete`.
    func whiteboardEvents(_ input: WhiteboardImportInput) -> AsyncThrowingStream<GenerationEvent, Error> {
        run(
            WhiteboardImportSubscription(input: input),
            operation: "WhiteboardImport",
            fallbackMessage: "Unable to read that whiteboard."
        ) { data in
            let event = data.whiteboardImport
            if let failed = event.asGenerationFailed { return .failed(failed.message) }
            return Self.step(Self.event(from: event))
        }
    }

    /// The coach chat's preview, streamed the same way as `events()` but
    /// saved as nothing: it ends with `.preview(draft)`.
    func previewEvents(_ request: WorkoutPreviewRequest) -> AsyncThrowingStream<GenerationEvent, Error> {
        run(
            WorkoutPreviewSubscription(
                request: request.request.map { .some($0) } ?? .none,
                scheduledDate: request.scheduledDate.map { .some($0) } ?? .none,
                conversationId: request.conversationId.map { .some($0) } ?? .none,
                reviseDraftId: request.reviseDraftId.map { .some($0) } ?? .none,
                feedback: request.feedback.map { .some($0) } ?? .none
            ),
            operation: "WorkoutPreview",
            fallbackMessage: "Unable to preview a workout."
        ) { data in
            let event = data.workoutPreview
            if let failed = event.asGenerationFailed { return .failed(failed.message) }
            return Self.step(Self.event(from: event))
        }
    }

    /// Maps one result: `complete` (or a preview's draft) ends the stream.
    private static func step(_ event: GenerationEvent?) -> SubscriptionStep<GenerationEvent> {
        switch event {
        case let .complete(session)?: return .last(.complete(session))
        case let .preview(draft)?: return .last(.preview(draft))
        case let event?: return .event(event)
        case nil: return .skip
        }
    }

    private func run<Subscription: GraphQLSubscription>(
        _ subscription: Subscription,
        operation: String,
        fallbackMessage: String,
        step: @escaping (Subscription.Data) -> SubscriptionStep<GenerationEvent>
    ) -> AsyncThrowingStream<GenerationEvent, Error> {
        subscriptionStream(
            subscription,
            client: client,
            operation: operation,
            fallbackMessage: fallbackMessage,
            stallTimeout: stallTimeout,
            step: step
        )
    }

    // MARK: - Mapping

    static func event(from event: WorkoutGenerationSubscription.Data.WorkoutGeneration) -> GenerationEvent? {
        if let session = event.asGenerationSession {
            return .session(name: session.name, description: session.description, stimulus: session.stimulus)
        }
        if let block = event.asGenerationStrengthBlock {
            return .strengthBlock(order: block.order, name: block.name, instructions: block.instructions)
        }
        if let set = event.asGenerationStrengthSet {
            return .strengthSet(order: set.order, component: StrengthComponent(
                order: set.setOrder,
                reps: set.reps,
                weight: set.weight,
                rpe: set.rpe,
                exercise: ExerciseName(
                    name: set.exercise.name,
                    muscleGroups: ExerciseName.muscleGroups(fromCatalog: set.exercise.muscleGroups),
                    videoURL: set.exercise.videoUrl.flatMap(URL.init(string:))
                )
            ))
        }
        if let block = event.asGenerationHiitBlock {
            let hiit = block.hiitWorkout.fragments.generatedHiitWorkout
            return .hiitBlock(order: block.order, name: hiit.name ?? "Metcon", workout: HIITWorkoutItem(
                id: hiit.id,
                format: hiit.format,
                displayText: hiit.displayText,
                stimulus: hiit.stimulus,
                constraintType: hiit.constraintType,
                constraintMagnitude: hiit.constraintMagnitude,
                timeCap: hiit.timeCap,
                timingScheme: hiit.timingScheme.flatMap { WodTimerConfig(fragment: $0) },
                tags: [],
                name: hiit.name
            ))
        }
        if let draft = event.asGenerationDraftHiitBlock {
            return .hiitBlock(order: draft.order, name: draft.name, workout: Self.draftWorkout(
                name: draft.name, format: draft.format, displayText: draft.displayText, stimulus: draft.stimulus
            ))
        }
        if let complete = event.asGenerationComplete {
            return .complete(AssistantViewModel.session(from: complete.workout.fragments.sessionDetails))
        }
        return nil
    }

    static func event(from event: WhiteboardImportSubscription.Data.WhiteboardImport) -> GenerationEvent? {
        if let session = event.asGenerationSession {
            return .session(name: session.name, description: session.description, stimulus: session.stimulus)
        }
        if let block = event.asGenerationStrengthBlock {
            return .strengthBlock(order: block.order, name: block.name, instructions: block.instructions)
        }
        if let set = event.asGenerationStrengthSet {
            return .strengthSet(order: set.order, component: StrengthComponent(
                order: set.setOrder,
                reps: set.reps,
                weight: set.weight,
                rpe: set.rpe,
                exercise: ExerciseName(
                    name: set.exercise.name,
                    muscleGroups: ExerciseName.muscleGroups(fromCatalog: set.exercise.muscleGroups),
                    videoURL: set.exercise.videoUrl.flatMap(URL.init(string:))
                )
            ))
        }
        if let draft = event.asGenerationDraftHiitBlock {
            return .hiitBlock(order: draft.order, name: draft.name, workout: Self.draftWorkout(
                name: draft.name, format: draft.format, displayText: draft.displayText, stimulus: draft.stimulus
            ))
        }
        if let complete = event.asGenerationComplete {
            return .complete(AssistantViewModel.session(from: complete.workout.fragments.sessionDetails))
        }
        return nil
    }
}

extension WorkoutGenerationStream {
    static func event(from event: WorkoutPreviewSubscription.Data.WorkoutPreview) -> GenerationEvent? {
        if let session = event.asGenerationSession {
            return .session(name: session.name, description: session.description, stimulus: session.stimulus)
        }
        if let block = event.asGenerationStrengthBlock {
            return .strengthBlock(order: block.order, name: block.name, instructions: block.instructions)
        }
        if let set = event.asGenerationStrengthSet {
            return .strengthSet(order: set.order, component: StrengthComponent(
                order: set.setOrder,
                reps: set.reps,
                weight: set.weight,
                rpe: set.rpe,
                exercise: ExerciseName(
                    name: set.exercise.name,
                    muscleGroups: ExerciseName.muscleGroups(fromCatalog: set.exercise.muscleGroups),
                    videoURL: set.exercise.videoUrl.flatMap(URL.init(string:))
                )
            ))
        }
        if let block = event.asGenerationHiitBlock {
            let hiit = block.hiitWorkout.fragments.generatedHiitWorkout
            return .hiitBlock(order: block.order, name: hiit.name ?? "Metcon", workout: HIITWorkoutItem(
                id: hiit.id,
                format: hiit.format,
                displayText: hiit.displayText,
                stimulus: hiit.stimulus,
                constraintType: hiit.constraintType,
                constraintMagnitude: hiit.constraintMagnitude,
                timeCap: hiit.timeCap,
                timingScheme: hiit.timingScheme.flatMap { WodTimerConfig(fragment: $0) },
                tags: [],
                name: hiit.name
            ))
        }
        if let draft = event.asGenerationDraftHiitBlock {
            return .hiitBlock(order: draft.order, name: draft.name, workout: Self.draftWorkout(
                name: draft.name, format: draft.format, displayText: draft.displayText, stimulus: draft.stimulus
            ))
        }
        if let preview = event.asGenerationPreview {
            return .preview(WorkoutDraftPreview(id: preview.draft.id, revision: preview.draft.revision, message: preview.draft.message))
        }
        return nil
    }

    /// A metcon that isn't saved yet (a whiteboard import's, or one written
    /// for a request): no id or timing, just enough to draw the card until
    /// the saved session in `complete` replaces it.
    static func draftWorkout(name: String, format: String, displayText: String, stimulus: String) -> HIITWorkoutItem {
        HIITWorkoutItem(
            id: 0,
            format: format,
            displayText: displayText,
            stimulus: stimulus,
            constraintType: "",
            constraintMagnitude: 0,
            timeCap: nil,
            timingScheme: nil,
            tags: [],
            name: name
        )
    }
}

/// Folds streamed events into the session the Assistant renders. Pure, so the
/// ordering rules are testable without a server.
struct GenerationProgress {
    private struct Header {
        let name: String
        let description: String
        let stimulus: String
    }

    private struct Strength {
        let name: String
        let instructions: String
        var sets: [StrengthComponent] = []
    }

    /// The day the streamed session is for, until the saved one says.
    let scheduledDate: Date
    private var header: Header?
    private var strength: [Int: Strength] = [:]
    private var hiit: [Int: (name: String, workout: HIITWorkoutItem)] = [:]
    private var saved: AssistantSession?
    /// A preview's draft, once it's whole. The blocks stay the streamed ones.
    private(set) var draft: WorkoutDraftPreview?

    /// Generation programs today; a whiteboard import passes the day it's for.
    init(scheduledDate: Date = Date()) {
        self.scheduledDate = scheduledDate
    }

    /// True once the saved session has arrived.
    var isComplete: Bool { saved != nil }

    mutating func apply(_ event: GenerationEvent) {
        switch event {
        case let .session(name, description, stimulus):
            // A second header means the server restarted generation (the
            // socket reconnected); drop what the first attempt sent.
            self = GenerationProgress(scheduledDate: scheduledDate)
            header = Header(name: name, description: description, stimulus: stimulus)
        case let .strengthBlock(order, name, instructions):
            strength[order] = Strength(name: name, instructions: instructions)
        case let .strengthSet(order, component):
            strength[order]?.sets.append(component)
        case let .hiitBlock(order, name, workout):
            hiit[order] = (name, workout)
        case let .complete(session):
            saved = session
        case let .preview(preview):
            draft = preview
        }
    }

    /// What to show right now: the saved session once it's in, otherwise the
    /// blocks streamed so far in session order. Nil until the header arrives.
    var session: AssistantSession? {
        if let saved { return saved }
        guard let header else { return nil }

        let orders = Set(strength.keys).union(hiit.keys).sorted()
        let blocks = orders.enumerated().compactMap { index, order -> AssistantBlock? in
            let letter = AssistantFormatting.blockLetter(index)
            if let piece = strength[order] {
                let workout = StrengthWorkout(
                    id: index,
                    name: piece.name,
                    instructions: piece.instructions,
                    components: piece.sets.sorted { $0.order < $1.order }
                )
                return AssistantBlock(id: order, label: piece.name, letter: letter, kind: .strength(workout))
            }
            if let piece = hiit[order] {
                return AssistantBlock(id: order, label: piece.name, letter: letter, kind: .hiit(piece.workout))
            }
            return nil
        }

        return AssistantSession(
            name: header.name,
            description: header.description,
            stimulus: header.stimulus,
            coaching: nil,
            scheduledDate: scheduledDate,
            blocks: blocks
        )
    }
}
