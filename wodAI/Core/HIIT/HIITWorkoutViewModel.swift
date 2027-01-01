//
//  HIITWorkoutViewModel.swift
//  wodAI

import Foundation
import SwiftUI
import Combine
import WodAiAPI

struct HIITWorkoutTag: Identifiable, Hashable {
    let id: Int
    let name: String
}

/// A piece of equipment a metcon needs.
struct RequiredEquipment: Identifiable, Hashable {
    let id: Int
    let name: String
}

struct HIITWorkoutItem: Identifiable, Hashable {
    let id: Int
    let format: String?
    var displayText: String
    let stimulus: String
    let constraintType: String
    let constraintMagnitude: Int
    let timeCap: Int?
    let timingScheme: WodTimerConfig?
    let tags: [HIITWorkoutTag]
    /// The workout's own name, e.g. "Fran". Most generated metcons have none.
    var name: String? = nil
    /// The athlete's own stimulus for this metcon on their session: target RPE
    /// and how to pace it. Only set for a piece opened from a generated session;
    /// `stimulus` is the workout's generic description.
    var pieceStimulus: String? = nil
    /// The movement lines as prescribed, in order. Empty when the workout
    /// has none (older rows), and the card falls back to `displayText`.
    var lines: [HIITLine] = []
    /// The blocks of a compound piece, in order; empty for a single block.
    var parts: [HIITPartHeader] = []
    /// Whether the athlete changed their copy (swapped a movement, adjusted a
    /// line); MetconView then offers Reset where the bookmark would be.
    var modified: Bool = false
    /// The classified scheme the feed's Format menu filters on; nil when the
    /// server hasn't classified it (or the workout didn't come from the feed).
    var metconFormat: FeedFormat? = nil
    /// The header the server builds from the classified format and the timer
    /// ("AMRAP 20", "E2MOM 16", "For Time, 15:00 cap"; a timed interval is two
    /// rows split by a newline, "For 5 rounds,\nIn 5 minutes complete:"); nil
    /// when it can't, and `header` falls back to `format`. Display only:
    /// `format` still drives logic (completion kind, analytics).
    var formatHeader: String? = nil

    /// The row after the lines, for a timed interval: "Rest for 1 minute" or
    /// "Rest for remaining time"; nil otherwise.
    var formatFooter: String? = nil

    /// What its movements can't be done without, by name (feed only; empty
    /// for bodyweight). Optional equipment isn't listed.
    var requiredEquipment: [RequiredEquipment] = []

    /// What the prescription card shows above the lines.
    var header: String? { formatHeader ?? format }

    /// What to call it on screen: its name when it has one, otherwise
    /// "Metcon". A named workout implies it's a metcon, so the name wins.
    var title: String {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Metcon" : trimmed
    }

    static func == (lhs: HIITWorkoutItem, rhs: HIITWorkoutItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// Heart rate on the completion screen: being summarized, summarized, or
/// recorded but not summarizable (the server call failed or nothing valid
/// arrived). `.none` when no device was recording.
enum CompletionHeartRate: Equatable {
    case none
    case analyzing
    case ready(HeartRateSummary, [HeartRatePoint], zoneThresholds: [Int])
    case unavailable
}

enum WorkoutExecutionState {
    case idle
    case countingDown(endTime: Date)   // pre-roll "get ready" before the clock
    case running(startTime: Date, priorElapsed: TimeInterval)
    case paused(elapsed: TimeInterval)
}

class HIITWorkoutViewModel: ObservableObject {
    @Published var currentWorkout: HIITWorkoutItem?
    @Published var isFavorited: Bool = false
    @Published var isFavoriteLoading: Bool = false

    /// Current user's rating for the workout: 1 = liked, -1 = disliked, 0 = none.
    @Published var likeScore: Int = 0
    @Published var isLikeLoading: Bool = false
    @Published var executionState: WorkoutExecutionState = .idle

    /// Set when a workout is finished — drives presentation of the completion
    /// screen. Cleared once the result is submitted (or skipped) and the feed
    /// advances to the next workout.
    @Published var completionDraft: WorkoutCompletionDraft?

    /// Set when submitting a completion fails. The completion screen stays up
    /// and shows this so the user can retry — the result is theirs and must not
    /// be silently discarded.
    @Published var completionError: String?
    /// True while the completion mutation is in flight (disables Done/Skip).
    @Published var isSubmittingCompletion = false

    /// Heart rate for the completion screen. Separate from `completionDraft`
    /// because it arrives after the screen is already up.
    @Published var completionHeartRate: CompletionHeartRate = .none
    /// bpm where zones 1–5 start, once the sensor session is open; empty
    /// without a device. Drives the live zone on the timer.
    @Published var heartRateZoneThresholds: [Int] = []

    /// User-editable time cap (seconds) for For-Time workouts, seeded from the
    /// workout's `timeCap`. `nil` means no cap (count up).
    @Published var editableTimeCap: Int?

    /// Length of the pre-workout "get ready" countdown, in seconds.
    static let getReadySeconds: TimeInterval = 10

    private let network = Network.shared
    /// Called once a result is saved on the server (Done or Skip, not
    /// Discard), so an owner such as the block pager can move on.
    private let onCompleted: (() -> Void)?
    /// Called after a swap or adjustment is saved, with the updated workout, so an owner
    /// such as the block pager shows it when the block is reopened.
    private let onWorkoutChanged: ((HIITWorkoutItem) -> Void)?
    /// Where this metcon was opened from, for its `metcon_*` events; nil
    /// sends none (a session block).
    private let analytics: MetconAnalyticsContext?
    private let track: (AnalyticsEvent) -> Void

    /// Set while a movement swap is being saved, and when one failed.
    @Published var isSwapping = false
    @Published var swapError: String?
    /// Set while a line's numbers are being saved, and when that failed.
    @Published var isAdjusting = false
    @Published var adjustError: String?
    /// Set while a reset to the prescribed version is being saved.
    @Published var isResetting = false

    /// Whether a swap, adjustment or reset is being saved; lines aren't editable meanwhile.
    var isEditingPiece: Bool { isSwapping || isAdjusting || isResetting }
    /// What each line can be swapped for, keyed by `HIITLine.id`; empty until
    /// `loadSwapOptions()` returns.
    @Published var swapOptions: [String: [SwapOption]] = [:]

    private var timerCancellable: AnyCancellable?
    /// Records heart rate for the current run; nil without a device.
    private var sensorRecorder: WorkoutSensorRecorder?
    /// The finished run's sensor session, linked to the completion on submit.
    private var completionSessionId: String?
    /// When the clock first started and when the run finished, wall clock
    /// (pauses included), for the workout saved to Apple Health.
    private var runStartedAt: Date?
    private var runEndedAt: Date?
    /// The scheduled session piece this metcon was opened from, if any, and
    /// the WOD it holds. A result for that WOD is logged against the piece so
    /// the session shows it done after a reload.
    private let scheduledPiece: (pieceId: Int, workoutId: Int)?
    private let cueFeedback = TimerCueFeedback()
    private var lastCountdownTick: Int?
    /// Elapsed seconds at the clock's last tick, so each interval cue plays
    /// once, and the whole second last shown.
    private var lastCueElapsed: TimeInterval = 0
    private var lastShownSecond = 0

    /// `pieceId` is the session's WorkoutHiitPiece id when the metcon is
    /// opened from a scheduled session; nil elsewhere (e.g. saved workouts).
    /// `initiallySaved` is the bookmark shown until `isSaved` answers: true
    /// from the Saved list, false elsewhere (the feed), so it doesn't flicker.
    init(
        preloaded: HIITWorkoutItem,
        pieceId: Int? = nil,
        initiallySaved: Bool = false,
        analytics: MetconAnalyticsContext? = nil,
        track: @escaping (AnalyticsEvent) -> Void = AnalyticsService.capture,
        onCompleted: (() -> Void)? = nil,
        onWorkoutChanged: ((HIITWorkoutItem) -> Void)? = nil
    ) {
        self.currentWorkout = preloaded
        self.onCompleted = onCompleted
        self.onWorkoutChanged = onWorkoutChanged
        self.analytics = analytics
        self.track = track
        self.scheduledPiece = pieceId.map { (pieceId: $0, workoutId: preloaded.id) }
        self.editableTimeCap = preloaded.timeCap
        self.isFavorited = initiallySaved
        fetchLikeScore(workoutId: preloaded.id)
    }

    // MARK: - Computed state

    var isExecuting: Bool {
        if case .running = executionState { return true }
        return false
    }

    var isPaused: Bool {
        if case .paused = executionState { return true }
        return false
    }

    var isCountingDown: Bool {
        if case .countingDown = executionState { return true }
        return false
    }

    /// Whole seconds left in the get-ready countdown, or `nil` when not counting.
    var countdownRemaining: Int? {
        guard case .countingDown(let end) = executionState else { return nil }
        return max(0, Int(ceil(end.timeIntervalSinceNow)))
    }

    var elapsedSeconds: TimeInterval {
        switch executionState {
        case .idle: return 0
        case .countingDown: return 0
        case .running(let start, let prior): return prior + Date().timeIntervalSince(start)
        case .paused(let elapsed): return elapsed
        }
    }

    /// A For-Time workout, whose cap is user-editable before starting.
    var isForTime: Bool {
        currentWorkout?.format?.lowercased().contains("for time") ?? false
    }

    /// The timing configuration driving the engine: the editable-cap config for
    /// For-Time workouts, the backend `timingScheme` otherwise, or a defensive
    /// fallback when the workout has no scheme.
    var activeConfig: WodTimerConfig {
        guard let workout = currentWorkout else { return .fallback(timeCap: nil) }
        if isForTime {
            return .forTime(timeCap: editableTimeCap)
        }
        if let scheme = workout.timingScheme {
            return scheme
        }
        return .fallback(timeCap: workout.timeCap)
    }

    var readout: TimerReadout {
        activeConfig.readout(atElapsed: elapsedSeconds)
    }

    // MARK: - Save

    func fetchIsSaved(workoutId: Int) {
        #if DEBUG
        // The live API rejects the stand-in token, which signs the app out.
        if UITestMode.isActive { return }
        #endif
        network.client.fetch(
            query: IsSavedQuery(workoutId: workoutId),
            cachePolicy: .fetchIgnoringCacheCompletely
        ) { [weak self] result in
            Task { @MainActor [weak self] in
                if case .success(let graphQLResult) = result,
                   let value = graphQLResult.data?.isSaved {
                    self?.isFavorited = value
                }
            }
        }
    }

    func toggleSaved() {
        guard let id = currentWorkout?.id, !isFavoriteLoading else { return }
        let newValue = !isFavorited
        isFavorited = newValue
        isFavoriteLoading = true

        let finish: (Bool) -> Void = { [weak self] succeeded in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isFavoriteLoading = false
                guard succeeded else { self.isFavorited = !newValue; return }
                self.trackMetcon { .metconSaved($0, saved: newValue) }
            }
        }
        if newValue {
            network.client.perform(mutation: SaveHiitWorkoutMutation(id: id)) { result in
                if case .success(let r) = result, r.errors?.isEmpty ?? true { finish(true) } else { finish(false) }
            }
        } else {
            network.client.perform(mutation: UnsaveHiitWorkoutMutation(id: id)) { result in
                if case .success(let r) = result, r.errors?.isEmpty ?? true { finish(true) } else { finish(false) }
            }
        }
    }

    // MARK: - Analytics

    /// Sends a `metcon_*` event about the current workout, if this metcon
    /// was opened somewhere that tracks them.
    private var didTrackView = false

    /// `metcon_viewed`, once per view model (MetconView's onAppear runs again
    /// when the timer cover closes).
    func trackViewedOnce() {
        guard !didTrackView else { return }
        didTrackView = true
        trackMetcon { .metconViewed($0) }
    }

    private func trackMetcon(_ event: (MetconEventInfo) -> AnalyticsEvent) {
        guard let analytics, let workout = currentWorkout else { return }
        track(event(analytics.info(for: workout)))
    }

    // MARK: - Like / Dislike

    func fetchLikeScore(workoutId: Int) {
        #if DEBUG
        // The live API rejects the stand-in token, which signs the app out.
        if UITestMode.isActive { return }
        #endif
        network.client.fetch(
            query: HiitWorkoutLikeQuery(workoutId: workoutId),
            cachePolicy: .fetchIgnoringCacheCompletely
        ) { [weak self] result in
            Task { @MainActor [weak self] in
                if case .success(let graphQLResult) = result {
                    self?.likeScore = graphQLResult.data?.hiitWorkoutLike ?? 0
                }
            }
        }
    }

    func toggleLike() {
        setLikeScore(likeScore == 1 ? 0 : 1)
    }

    func toggleDislike() {
        setLikeScore(likeScore == -1 ? 0 : -1)
    }

    private func setLikeScore(_ newScore: Int) {
        guard let id = currentWorkout?.id, !isLikeLoading else { return }
        let previousScore = likeScore
        likeScore = newScore
        isLikeLoading = true

        network.client.perform(
            mutation: LikeHiitWorkoutMutation(workoutId: id, score: newScore)
        ) { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLikeLoading = false

                switch result {
                case .success(let graphQLResult):
                    if let errors = graphQLResult.errors, !errors.isEmpty {
                        let messages = errors.compactMap { $0.message }.joined(separator: "; ")
                        TelemetryService.captureGraphQLErrors(messages: messages, operation: "LikeHiitWorkout")
                        self.likeScore = previousScore
                    }
                case .failure(let networkError):
                    TelemetryService.captureError(networkError, tags: ["operation": "LikeHiitWorkout"])
                    self.likeScore = previousScore
                }
            }
        }
    }

    // MARK: - Execution control

    func startExecution() {
        trackMetcon { .metconStarted($0) }
        setScreenAwake(true)
        // Give the remembered device the countdown to reconnect.
        Task { @MainActor in SensorManager.shared.prepareForWorkout() }
        cueFeedback.start()
        lastCountdownTick = nil
        executionState = .countingDown(endTime: Date().addingTimeInterval(Self.getReadySeconds))
        startCountdownTimer()
    }

    /// Cancel the get-ready countdown and return to idle (e.g. a mis-tap).
    func cancelCountdown() {
        setScreenAwake(false)
        timerCancellable?.cancel()
        cueFeedback.stop()
        executionState = .idle
    }

    /// Skip the rest of the get-ready countdown: "go" now.
    func skipCountdown() {
        guard isCountingDown else { return }
        timerCancellable?.cancel()
        cueFeedback.play(.go)
        beginRunning()
    }

    /// Countdown fired: begin the actual workout clock.
    private func beginRunning() {
        timerCancellable?.cancel()
        let now = Date()
        runStartedAt = now
        runEndedAt = nil
        executionState = .running(startTime: now, priorElapsed: 0)
        lastCueElapsed = 0
        lastShownSecond = 0
        startTimer()
        startSensorRecording()
    }

    private func startCountdownTimer() {
        // Fire the first tick immediately — the publisher's first tick is delayed.
        if let remaining = countdownRemaining {
            lastCountdownTick = remaining
            countdownSecond(remaining)
        }
        // Fine interval so "go" lands on time and each integer boundary is caught.
        timerCancellable = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, case .countingDown = self.executionState else { return }
                let remaining = self.countdownRemaining ?? 0
                if remaining <= 0 {
                    self.cueFeedback.play(.go)
                    self.beginRunning()
                    return
                }
                if remaining != self.lastCountdownTick {
                    self.lastCountdownTick = remaining
                    self.countdownSecond(remaining)
                    self.objectWillChange.send()
                }
            }
    }

    /// The get-ready countdown taps every second and beeps on the last ones,
    /// the same as the end of an interval, so "go" is the fifth beep.
    private func countdownSecond(_ remaining: Int) {
        if WodTimerConfig.cueTickSeconds.contains(TimeInterval(remaining)) {
            cueFeedback.play(.tick)
        } else {
            cueFeedback.tap()
        }
    }

    func pauseExecution() {
        let elapsed = elapsedSeconds
        timerCancellable?.cancel()
        cueFeedback.stop()
        executionState = .paused(elapsed: elapsed)
    }

    func resumeExecution() {
        let prior = elapsedSeconds
        cueFeedback.start()
        executionState = .running(startTime: Date(), priorElapsed: prior)
        lastCueElapsed = prior
        startTimer()
    }

    func exitExecution() {
        timerCancellable?.cancel()
        cueFeedback.stop()
        executionState = .idle
        setScreenAwake(false)
        abandonSensorRecording()
    }

    func finishExecution() {
        timerCancellable?.cancel()
        // Capture the finished workout + elapsed time BEFORE resetting to idle,
        // so the completion screen can seed the recorded result.
        let captured = elapsedSeconds
        // Long enough for a time's-up beep to finish.
        cueFeedback.stop(after: 0.8)
        setScreenAwake(false)
        guard let workout = currentWorkout else {
            executionState = .idle
            abandonSensorRecording()
            return
        }
        executionState = .idle
        runEndedAt = Date()
        finishSensorRecording()

        var draft = WorkoutCompletionDraft(
            id: workout.id,
            workout: workout,
            capturedElapsed: captured
        )
        // Seed the For-Time finish time from the captured elapsed so the editor
        // opens pre-filled; other kinds are seeded by the view.
        if draft.kind == .forTime {
            draft.durationSeconds = max(0, Int(captured.rounded()))
        }
        completionDraft = draft
    }

    /// Ticks ten times a second so interval beeps land on time, but redraws
    /// only when the shown second changes.
    private func startTimer() {
        timerCancellable = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                let elapsed = self.elapsedSeconds
                let config = self.activeConfig
                if let cue = config.cue(from: self.lastCueElapsed, to: elapsed) {
                    self.cueFeedback.play(cue)
                }
                self.lastCueElapsed = elapsed
                if config.readout(atElapsed: elapsed).isComplete {
                    self.finishExecution()
                    return
                }
                let second = Int(elapsed)
                if second != self.lastShownSecond {
                    self.lastShownSecond = second
                    self.objectWillChange.send()
                }
            }
    }

    /// Persist the edited completion result, then advance to the next workout.
    /// Called from the completion screen's Done button. The draft is NOT cleared
    /// up front — the screen stays up until the mutation succeeds, so a failure
    /// can be retried without the user re-entering anything.
    func submitCompletion(_ draft: WorkoutCompletionDraft) {
        Task { await performCompletion(draft) }
    }

    /// Dismiss the completion screen without recording numeric results, sending
    /// only the perceived-effort score if the user set one, then advance.
    func skipCompletion(_ draft: WorkoutCompletionDraft) {
        // Preserve RPE on skip; drop only the numeric result edits.
        var effortOnly = draft
        effortOnly.durationSeconds = nil
        effortOnly.roundsCompleted = nil
        effortOnly.repsCompleted = nil
        Task { await performCompletion(effortOnly) }
    }

    @MainActor
    private func performCompletion(_ draft: WorkoutCompletionDraft) async {
        guard !isSubmittingCompletion else { return }
        isSubmittingCompletion = true
        completionError = nil
        defer { isSubmittingCompletion = false }

        // Only a result for the piece's own WOD belongs to the piece; the
        // server rejects any other pairing.
        let pieceId = scheduledPiece.flatMap { $0.workoutId == draft.id ? $0.pieceId : nil }

        do {
            let result = try await withCheckedThrowingContinuation { continuation in
                Network.shared.client.perform(
                    mutation: CompleteHiitWorkoutMutation(
                        id: draft.id,
                        durationSeconds: draft.durationSeconds.map { .some($0) } ?? .none,
                        roundsCompleted: draft.roundsCompleted.map { .some($0) } ?? .none,
                        repsCompleted: draft.repsCompleted.map { .some($0) } ?? .none,
                        perceivedEffort: draft.perceivedEffort.map { .some($0) } ?? .none,
                        notes: .none,
                        sessionId: completionSessionId.map { .some($0) } ?? .none,
                        pieceId: pieceId.map { .some($0) } ?? .none
                    )
                ) { result in
                    continuation.resume(with: result)
                }
            }
            if let errors = result.errors, !errors.isEmpty {
                let messages = errors.compactMap { $0.message }.joined(separator: "; ")
                TelemetryService.captureGraphQLErrors(messages: messages, operation: "CompleteHiitWorkout")
                completionError = "We couldn't save your result. Please try again."
                return
            }
            TelemetryService.captureMessage("workout.hiit_completed")
            let withScore = draft.durationSeconds != nil || draft.roundsCompleted != nil || draft.repsCompleted != nil
            trackMetcon {
                .metconCompleted($0, durationSeconds: draft.durationSeconds, rpe: draft.perceivedEffort, withScore: withScore)
            }
            saveToHealth(completionId: result.data?.completeHiitWorkout.id, pieceId: pieceId, title: draft.workout.title)
        } catch {
            print("⚠️ Failed to complete workout: \(error)")
            TelemetryService.captureError(error, tags: ["operation": "CompleteHiitWorkout"])
            completionError = "We couldn't save your result. Check your connection and try again."
            return
        }

        // Only past this point is the result safely on the server.
        completionDraft = nil
        clearCompletionHeartRate()
        onCompleted?()
    }

    // MARK: - Movement swap

    /// Swaps are saved on the session piece's own copy, so only a metcon
    /// opened from a session, with structured lines, can be changed.
    var canSwap: Bool {
        scheduledPiece != nil && !(currentWorkout?.lines.isEmpty ?? true)
    }

    /// Loads what each line can be swapped for (`swapOptions`), keyed by
    /// `HIITLine.id`. Each option already reads as the line will after the
    /// swap, so a pick shows at once. Failing leaves the menus with search only.
    @MainActor
    func loadSwapOptions() async {
        guard canSwap, let pieceId = scheduledPiece?.pieceId else { return }
        do {
            let result = try await withCheckedThrowingContinuation { continuation in
                Network.shared.client.fetch(
                    query: HiitSwapOptionsQuery(pieceId: pieceId),
                    cachePolicy: .fetchIgnoringCacheCompletely
                ) { continuation.resume(with: $0) }
            }
            guard let data = result.data, let lines = currentWorkout?.lines else { return }
            var byLine: [String: [SwapOption]] = [:]
            for entry in data.hiitSwapOptions {
                guard let line = lines.first(where: { $0.line == entry.line && $0.partId == entry.partId }) else { continue }
                byLine[line.id] = entry.options.map { SwapOption(option: $0, for: line) }
            }
            swapOptions = byLine
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "HiitSwapOptions"])
        }
    }

    /// Replaces `line`'s movement with `exerciseId` on the server. With a
    /// `preview` (a suggestion), the card shows it right away and goes back if
    /// the save fails. The server converts the line for the new movement, so
    /// the saved lines and text replace whatever was shown.
    @MainActor
    func swapMovement(_ line: HIITLine, to exerciseId: Int, preview: HIITLine? = nil) async {
        guard let pieceId = scheduledPiece?.pieceId, !isEditingPiece, let before = currentWorkout else { return }
        isSwapping = true
        swapError = nil
        defer { isSwapping = false }
        if let preview, let index = before.lines.firstIndex(where: { $0.id == line.id }) {
            var shown = before
            shown.lines[index] = preview
            shown.modified = true
            currentWorkout = shown
        }
        do {
            let result = try await withCheckedThrowingContinuation { continuation in
                Network.shared.client.perform(
                    mutation: SwapHiitMovementMutation(
                        pieceId: pieceId,
                        line: line.line,
                        partId: line.partId.map { .some($0) } ?? .none,
                        exerciseId: exerciseId
                    )
                ) { continuation.resume(with: $0) }
            }
            if let errors = result.errors, !errors.isEmpty {
                let messages = errors.compactMap { $0.message }.joined(separator: "; ")
                TelemetryService.captureGraphQLErrors(messages: messages, operation: "SwapHiitMovement")
                currentWorkout = before
                swapError = "We couldn't swap that movement. Please try again."
                return
            }
            guard let saved = result.data?.swapHiitMovement else { currentWorkout = before; return }
            var workout = before
            workout.lines = saved.prescriptions.map { HIITLine(fragment: $0.fragments.hiitLineFields) }
            workout.displayText = saved.displayText
            workout.modified = saved.modified
            currentWorkout = workout
            onWorkoutChanged?(workout)
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "SwapHiitMovement"])
            currentWorkout = before
            swapError = "We couldn't swap that movement. Check your connection and try again."
            return
        }
        // What's offered depends on the block's movements, which just changed.
        await loadSwapOptions()
    }

    // MARK: - Line adjustment

    /// Changes a line's numbers on the session piece's own copy, in the units
    /// written: `amount`, and/or `load` (`clearLoad` removes it). The card shows
    /// the change right away and goes back if the save fails; the saved lines
    /// and text then replace it.
    @MainActor
    func adjustLine(_ line: HIITLine, amount: Double? = nil, load: Double? = nil, clearLoad: Bool = false) async {
        guard let pieceId = scheduledPiece?.pieceId, !isEditingPiece, let before = currentWorkout else { return }
        guard amount != nil || load != nil || clearLoad else { return }
        isAdjusting = true
        adjustError = nil
        defer { isAdjusting = false }
        if let index = before.lines.firstIndex(where: { $0.id == line.id }) {
            var shown = before
            shown.lines[index] = line.adjusted(amount: amount, load: load, clearLoad: clearLoad)
            shown.modified = true
            currentWorkout = shown
        }
        do {
            let result = try await withCheckedThrowingContinuation { continuation in
                Network.shared.client.perform(
                    mutation: AdjustHiitLineMutation(
                        pieceId: pieceId,
                        line: line.line,
                        partId: line.partId.map { .some($0) } ?? .none,
                        amount: amount.map { .some($0) } ?? .none,
                        load: load.map { .some($0) } ?? .none,
                        clearLoad: clearLoad ? .some(true) : .none
                    )
                ) { continuation.resume(with: $0) }
            }
            if let errors = result.errors, !errors.isEmpty {
                let messages = errors.compactMap { $0.message }.joined(separator: "; ")
                TelemetryService.captureGraphQLErrors(messages: messages, operation: "AdjustHiitLine")
                currentWorkout = before
                adjustError = "We couldn't save that change. Please try again."
                return
            }
            guard let saved = result.data?.adjustHiitLine else { currentWorkout = before; return }
            var workout = before
            workout.lines = saved.prescriptions.map { HIITLine(fragment: $0.fragments.hiitLineFields) }
            workout.displayText = saved.displayText
            workout.modified = saved.modified
            currentWorkout = workout
            onWorkoutChanged?(workout)
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "AdjustHiitLine"])
            currentWorkout = before
            adjustError = "We couldn't save that change. Check your connection and try again."
            return
        }
        // Suggestions read as the line will after a swap, so they follow its numbers.
        await loadSwapOptions()
    }

    // MARK: - Reset

    /// Puts the session piece back as it was prescribed, undoing every swap
    /// and adjustment. The server's lines and text replace what's shown; on
    /// failure nothing changes and the error shows under the card.
    @MainActor
    func resetPiece() async {
        guard let pieceId = scheduledPiece?.pieceId, !isEditingPiece, let before = currentWorkout, before.modified else { return }
        isResetting = true
        adjustError = nil
        swapError = nil
        defer { isResetting = false }
        do {
            let result = try await withCheckedThrowingContinuation { continuation in
                Network.shared.client.perform(mutation: ResetHiitPieceMutation(pieceId: pieceId)) { continuation.resume(with: $0) }
            }
            if let errors = result.errors, !errors.isEmpty {
                let messages = errors.compactMap { $0.message }.joined(separator: "; ")
                TelemetryService.captureGraphQLErrors(messages: messages, operation: "ResetHiitPiece")
                adjustError = "We couldn't reset this workout. Please try again."
                return
            }
            guard let saved = result.data?.resetHiitPiece else { return }
            var workout = before
            workout.lines = saved.prescriptions.map { HIITLine(fragment: $0.fragments.hiitLineFields) }
            workout.displayText = saved.displayText
            workout.modified = saved.modified
            currentWorkout = workout
            onWorkoutChanged?(workout)
        } catch {
            TelemetryService.captureError(error, tags: ["operation": "ResetHiitPiece"])
            adjustError = "We couldn't reset this workout. Check your connection and try again."
            return
        }
        await loadSwapOptions()
    }

    /// Abandon an unsaved completion result after a failure. Used by the "Discard"
    /// escape hatch so a persistent server error can't trap the user on the screen.
    func discardCompletion() {
        completionError = nil
        completionDraft = nil
        clearCompletionHeartRate()
    }

    // MARK: - Heart rate

    /// Opens a sensor session when the clock starts, if the user has a device
    /// and tracking on. The device may still be connecting; readings are
    /// recorded from whenever it arrives.
    private func startSensorRecording() {
        guard let workoutId = currentWorkout?.id else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sensors = SensorManager.shared
            guard sensors.isTrackingConfigured, let source = sensors.currentSource else { return }
            let recorder = WorkoutSensorRecorder(uploader: ApolloSessionTelemetryUploader(), samples: sensors.samples)
            self.sensorRecorder = recorder
            await recorder.start(workoutId: workoutId, source: source)
            // Still this run's recorder (not finished or exited meanwhile).
            if self.sensorRecorder === recorder {
                self.heartRateZoneThresholds = recorder.zoneThresholds
            }
        }
    }

    /// Closes the session; the completion screen shows "analyzing" until the
    /// server's summary comes back.
    private func finishSensorRecording() {
        heartRateZoneThresholds = []
        guard let recorder = sensorRecorder else {
            completionHeartRate = .none
            return
        }
        sensorRecorder = nil
        completionHeartRate = .analyzing
        Task { @MainActor [weak self] in
            // Known before the summary: Done may be tapped while it's pending,
            // and the completion still links the session.
            self?.completionSessionId = recorder.sessionId
            let summary = await recorder.finish()
            guard let self else { return }
            if recorder.sessionId == nil {
                self.completionHeartRate = .none
            } else if let summary {
                self.completionHeartRate = .ready(summary, recorder.points, zoneThresholds: recorder.zoneThresholds)
            } else {
                self.completionHeartRate = .unavailable
            }
        }
    }

    private func abandonSensorRecording() {
        heartRateZoneThresholds = []
        guard let recorder = sensorRecorder else { return }
        sensorRecorder = nil
        Task { @MainActor in await recorder.abandon() }
    }

    /// Hands the saved result to Apple Health: a metcon in a session adds its
    /// heart rate to the session's workout (written when the session
    /// completes); one done on its own is written now. Reads the heart rate
    /// before it's cleared.
    @MainActor
    private func saveToHealth(completionId: Int?, pieceId: Int?, title: String) {
        guard let start = runStartedAt else { return }
        var heartRate: [(date: Date, bpm: Double)] = []
        var kcal: Double?
        if case let .ready(summary, points, _) = completionHeartRate {
            heartRate = points.map { (start.addingTimeInterval($0.seconds), Double($0.bpm)) }
            kcal = summary.estimatedCalories
        }
        let health = HealthSync.shared
        if let pieceId {
            health.metconFinished(pieceId: pieceId, heartRate: heartRate, kcal: kcal)
        } else if let completionId {
            let end = runEndedAt ?? Date()
            Task {
                await health.metconFinished(completionId: completionId, title: title, start: start, end: end, heartRate: heartRate, kcal: kcal)
            }
        }
    }

    private func clearCompletionHeartRate() {
        completionSessionId = nil
        completionHeartRate = .none
    }

    /// Keeps the phone from locking mid-workout, which would also pause
    /// on-screen readings.
    private func setScreenAwake(_ awake: Bool) {
        Task { @MainActor in UIApplication.shared.isIdleTimerDisabled = awake }
    }

    // MARK: - Preview factory

    static func preview() -> HIITWorkoutViewModel {
        HIITWorkoutViewModel(preloaded: HIITWorkoutItem(
            id: 1,
            format: "For Time",
            displayText: "3 Rounds for Time:\n10 Burpee Box Jump-Overs (24/20\")\n15 Kettlebell Swings (53/35 lb)\n20 Wall Balls (20/14 lb)\n\nRest 90s between rounds",
            stimulus: "Cardiovascular Endurance",
            constraintType: "rounds",
            constraintMagnitude: 3,
            timeCap: nil,
            timingScheme: nil,
            tags: [
                HIITWorkoutTag(id: 1, name: "Strength"),
                HIITWorkoutTag(id: 2, name: "Cardio")
            ]
        ))
    }
}
