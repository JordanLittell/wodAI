//
//  MetconView.swift
//  wodAI
//
//  One metcon: the WOD card, the athlete's stimulus for it (from their
//  session), the workout's own description folded away, and Start, which runs
//  the timer and then the completion screen. Opened from the Workout page's
//  metcon feed (MetconFeedView), a session block (via the block pager) or a
//  saved workout.

import SwiftUI
import UIKit

struct MetconView: View {
    @StateObject private var viewModel: HIITWorkoutViewModel
    @State private var aboutExpanded = false
    /// The line whose movement is being searched for; presents the search sheet.
    @State private var searching: HIITLine?
    /// The line number being adjusted; presents LineAdjustSheet.
    @State private var adjusting: LineAdjustTarget?
    /// The line whose movement page is open (feed only).
    @State private var viewingMovement: HIITLine?
    /// The feed's movement page actions; nil elsewhere, where names stay plain.
    private let movementActions: MetconMovementActions?
    /// The feed's "I don't have this"; nil elsewhere, where equipment isn't listed.
    private let onMissingEquipment: ((RequiredEquipment) -> Void)?
    /// The feed's Previous / Next buttons either side of Start; nil
    /// elsewhere. Previous shows disabled on the feed's first card.
    private let onPrevious: (() -> Void)?
    private let canGoBack: Bool
    private let onNext: (() -> Void)?

    /// Opens a fixed metcon (a session block or a saved workout).
    /// `pieceId` is the session piece it was opened from, if any, so the
    /// result is logged against it. `onCompleted` runs once the result is saved;
    /// `onWorkoutChanged` after a movement swap or line adjustment is saved.
    /// `initiallySaved` and `analytics` come from where it was opened (the
    /// Saved list, the feed); see `HIITWorkoutViewModel`.
    init(
        preloaded: HIITWorkoutItem,
        pieceId: Int? = nil,
        initiallySaved: Bool = false,
        analytics: MetconAnalyticsContext? = nil,
        onPrevious: (() -> Void)? = nil,
        canGoBack: Bool = false,
        onNext: (() -> Void)? = nil,
        onCompleted: (() -> Void)? = nil,
        onWorkoutChanged: ((HIITWorkoutItem) -> Void)? = nil,
        movementActions: MetconMovementActions? = nil,
        onMissingEquipment: ((RequiredEquipment) -> Void)? = nil
    ) {
        self.onMissingEquipment = onMissingEquipment
        self.movementActions = movementActions
        self.onPrevious = onPrevious
        self.canGoBack = canGoBack
        self.onNext = onNext
        self._viewModel = StateObject(wrappedValue: HIITWorkoutViewModel(
            preloaded: preloaded,
            pieceId: pieceId,
            initiallySaved: initiallySaved,
            analytics: analytics,
            onCompleted: onCompleted,
            onWorkoutChanged: onWorkoutChanged
        ))
    }

    var body: some View {
        ZStack {
            Color("Background")
                .ignoresSafeArea()

            if let workout = viewModel.currentWorkout {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            workoutCard
                            if let onMissingEquipment, !workout.requiredEquipment.isEmpty {
                                equipmentRow(workout.requiredEquipment, onMissing: onMissingEquipment)
                            }
                            if let stimulus = workout.pieceStimulus, !stimulus.isEmpty {
                                pieceStimulus(stimulus)
                            }
                            if !workout.stimulus.isEmpty {
                                Text(workout.stimulus)
                                    .font(.subheadline)
                                    .foregroundColor(Color("SecondaryText"))
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 20)
                        .padding(.bottom, 120)
                    }

                    bottomBar
                }
            }
        }
        // The workout's name ("Fran") when it has one, else "Metcon". Set as
        // a principal item too, like StrengthWorkoutView, so it reads as the
        // screen's heading rather than a small label.
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(Color("PrimaryText"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .onAppear {
            if let id = viewModel.currentWorkout?.id {
                viewModel.fetchIsSaved(workoutId: id)
            }
            viewModel.trackViewedOnce()
        }
        // Single full-screen cover that swaps between the running timer and the
        // completion screen. Using one cover (instead of two) avoids the SwiftUI
        // race where dismissing the timer cover and presenting a completion cover
        // in the same state update (as `finishExecution()` does) can silently drop
        // the second presentation. When `finishExecution()` sets `executionState`
        // to `.idle` and `completionDraft` at once, the cover stays up and its
        // content switches from the timer to the completion screen.
        .fullScreenCover(isPresented: Binding(
            get: {
                viewModel.isExecuting || viewModel.isPaused || viewModel.isCountingDown
                    || viewModel.completionDraft != nil
            },
            set: { _ in }
        )) {
            if let draft = viewModel.completionDraft {
                HIITWorkoutCompletionView(
                    draft: draft,
                    heartRate: viewModel.completionHeartRate,
                    errorMessage: viewModel.completionError,
                    isSubmitting: viewModel.isSubmittingCompletion,
                    onDone: { viewModel.submitCompletion($0) },
                    onSkip: { viewModel.skipCompletion($0) },
                    onDiscard: { viewModel.discardCompletion() }
                )
            } else {
                WodTimerView(viewModel: viewModel)
            }
        }
    }

    private var title: String {
        viewModel.currentWorkout?.title ?? "Metcon"
    }

    // MARK: - Workout card

    private var workoutCard: some View {
        Group {
            if let workout = viewModel.currentWorkout, !workout.lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HIITPrescriptionCard(
                        format: workout.header,
                        lines: workout.lines,
                        parts: workout.parts,
                        footer: workout.formatFooter,
                        borderColor: cardBorderColor(for: viewModel.executionState),
                        borderWidth: (viewModel.isExecuting || viewModel.isPaused) ? 1.5 : 1,
                        swapping: viewModel.canSwap && !viewModel.isEditingPiece ? lineSwapping : nil,
                        onMovementTap: movementActions == nil ? nil : { viewingMovement = $0 }
                    ) {
                        cornerButton
                    }
                    if let error = viewModel.swapError ?? viewModel.adjustError {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
            } else {
                // Deprecated path: only older workouts without prescription lines.
                HIITWorkoutCard(
                    format: viewModel.currentWorkout?.format,
                    displayText: viewModel.currentWorkout?.displayText ?? "",
                    borderColor: cardBorderColor(for: viewModel.executionState),
                    borderWidth: (viewModel.isExecuting || viewModel.isPaused) ? 1.5 : 1
                ) {
                    bookmarkButton
                }
            }
        }
        .animation(.easeInOut(duration: 0.4), value: viewModel.isExecuting)
        .animation(.easeInOut(duration: 0.4), value: viewModel.isPaused)
        .sheet(item: $searching) { line in
            MovementSwapSheet(
                line: line,
                suggestions: viewModel.swapOptions[line.id] ?? [],
                onPickSuggestion: { option in
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await viewModel.swapMovement(line, to: option.preview.exerciseId, preview: option.preview) }
                },
                onPick: { candidate in
                    Task { await viewModel.swapMovement(line, to: candidate.id) }
                }
            )
        }
        .sheet(item: $adjusting) { target in
            LineAdjustSheet(line: target.line, field: target.field) { value in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task {
                    switch target.field {
                    case .amount: await viewModel.adjustLine(target.line, amount: value)
                    case .load: await viewModel.adjustLine(target.line, load: value, clearLoad: value == nil)
                    }
                }
            }
            .presentationDetents([.height(280)])
        }
        .sheet(item: $viewingMovement) { line in
            if let movementActions {
                MovementDetailView(
                    exerciseId: line.exerciseId,
                    name: line.name,
                    setExcluded: movementActions.setExcluded,
                    onExcluded: { movementActions.excluded(line.exerciseId, line.name) }
                )
            }
        }
        // Suggestions are fetched up front so the swap list shows them at once.
        .task(id: viewModel.canSwap) { await viewModel.loadSwapOptions() }
    }

    /// Tap a movement's name: opens the searchable swap list for that line.
    /// Tap its count or load: opens the adjustment sheet.
    private var lineSwapping: HIITLineSwapping {
        HIITLineSwapping(
            open: { searching = $0 },
            adjust: { adjusting = LineAdjustTarget(line: $0, field: $1) }
        )
    }

    // MARK: - Equipment

    /// What the metcon needs, a chip per piece; tapping one offers
    /// "I don't have this".
    private func equipmentRow(_ equipment: [RequiredEquipment], onMissing: @escaping (RequiredEquipment) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Equipment")
                .font(.headline)
                .foregroundColor(Color("PrimaryText"))
            WrappingLayout(spacing: 8) {
                ForEach(equipment) { piece in
                    Menu {
                        Button("I don't have this", systemImage: "minus.circle") { onMissing(piece) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(piece.name)
                                .font(.subheadline)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(Color("SecondaryText"))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundColor(Color("PrimaryText"))
                        .background(Capsule().fill(Color("Surface")))
                        .overlay(Capsule().stroke(Color("Border"), lineWidth: 1))
                    }
                    .accessibilityLabel(piece.name)
                    .accessibilityHint("Options if you don't have it")
                    .accessibilityIdentifier("equipment-\(piece.name)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Stimulus

    /// How the athlete should run this piece today: target RPE and pacing.
    private func pieceStimulus(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Stimulus")
                .font(.headline)
                .foregroundColor(Color("PrimaryText"))
            Text(text)
                .font(.subheadline)
                .foregroundColor(Color("PrimaryText"))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The workout's own, generic description: long, so folded away.
    private func about(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { aboutExpanded.toggle() }
            } label: {
                HStack {
                    Text("About this workout")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(aboutExpanded ? 180 : 0))
                }
                .foregroundColor(Color("SecondaryText"))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(aboutExpanded ? "Hides the description" : "Shows the description")

            if aboutExpanded {
                Text(text)
                    .font(.subheadline)
                    .foregroundColor(Color("SecondaryText"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        HStack(spacing: 10) {
            if let onPrevious {
                feedArrow("chevron.left", label: "Previous", hint: "Shows the metcon before this one",
                          identifier: "feedPreviousButton", enabled: canGoBack, action: onPrevious)
            }
            startButton
            if let onNext {
                feedArrow("chevron.right", label: "Next", hint: "Shows another metcon",
                          identifier: "feedNextButton", enabled: true, action: onNext)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal)
        .padding(.bottom, 20)
        .padding(.top, 12)
        .background(
            Color("Surface")
                .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: -5)
        )
    }

    // MARK: - Action buttons

    /// The feed's Previous / Next: matching icon-only buttons either side of
    /// Start, as tall as it (the bar's fixedSize) and the same width, so
    /// Start stays centred.
    private func feedArrow(
        _ icon: String,
        label: String,
        hint: String,
        identifier: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 56)
                .frame(maxHeight: .infinity)
                .foregroundColor(Color("BrandPrimary"))
                .background(Color("BrandPrimary").opacity(0.12))
                .cornerRadius(14)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityIdentifier(identifier)
    }

    private var startButton: some View {
        Button(action: { viewModel.startExecution() }) {
            HStack {
                Image(systemName: "play.fill")
                Text("Start").fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                LinearGradient(
                    colors: [Color("BrandPrimary"), Color("BrandSecondary")],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .foregroundColor(.white)
            .cornerRadius(14)
            .shadow(color: Color("BrandPrimary").opacity(0.3), radius: 8, x: 0, y: 4)
        }
    }

    // MARK: - Bookmark button

    /// Top right of the card. A session piece is the athlete's own copy, so
    /// it has no bookmark: once they've changed it, Reset puts it back as
    /// prescribed. Anything else (a saved workout) keeps the bookmark.
    @ViewBuilder
    private var cornerButton: some View {
        if viewModel.canSwap {
            if viewModel.currentWorkout?.modified == true {
                resetButton
            }
        } else {
            bookmarkButton
        }
    }

    private var resetButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            Task { await viewModel.resetPiece() }
        } label: {
            if viewModel.isResetting {
                ProgressView()
            } else {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color("BrandPrimary"))
            }
        }
        .disabled(viewModel.isEditingPiece || viewModel.isExecuting || viewModel.isPaused)
        .accessibilityHint("Puts this workout back as it was prescribed")
    }

    private var bookmarkButton: some View {
        Button(action: {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            viewModel.toggleSaved()
        }) {
            Image(systemName: viewModel.isFavorited ? "bookmark.fill" : "bookmark")
                .font(.system(size: 16, weight: .light))
                .foregroundColor(viewModel.isFavorited ? Color("BrandPrimary") : Color("SecondaryText"))
                .scaleEffect(viewModel.isFavorited ? 1.15 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.5), value: viewModel.isFavorited)
        }
        .disabled(viewModel.currentWorkout == nil || viewModel.isExecuting || viewModel.isPaused)
    }

    // MARK: - Helpers

    private func cardBorderColor(for state: WorkoutExecutionState) -> Color {
        switch state {
        case .idle:         return Color("Border")
        case .countingDown: return Color("BrandPrimary").opacity(0.45)
        case .running:      return Color.green.opacity(0.45)
        case .paused:       return Color.red.opacity(0.3)
        }
    }
}

// MARK: - Previews

#Preview("Metcon") {
    NavigationStack {
        MetconView(preloaded: HIITWorkoutViewModel.preview().currentWorkout!)
    }
}

#Preview("Metcon in a session") {
    var workout = HIITWorkoutViewModel.preview().currentWorkout!
    workout.pieceStimulus = "RPE 8. Builds the engine to hold a hard pace while your legs burn. "
        + "Pick a pace you can repeat every round, and keep the wall balls unbroken."
    return NavigationStack {
        MetconView(preloaded: workout, pieceId: 1)
    }
}

/// What the metcon feed lets a movement page do: save an exclusion
/// (exerciseId, excluded), then move the feed past the movement once one is
/// saved (exerciseId, name).
struct MetconMovementActions {
    let setExcluded: (Int, Bool) async throws -> Void
    let excluded: (Int, String) -> Void
}
