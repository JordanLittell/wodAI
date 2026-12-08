//
//  MovementDetailView.swift
//  wodAI
//
//  The page a tap on a movement in the metcon feed opens: its how-to video,
//  what it works and how it's done, and a button to stop seeing it. Excluding
//  is the athlete's Skills exclusion (setMovementExcluded): the feed, the
//  generators and the swap lists all leave the movement out from then on.
//  The caller does the mutation (`setExcluded`) so it can move the feed on.
//

import SwiftUI
import WodAiAPI

/// A movement as the page shows it. Mirrors `MovementQuery.Data.Movement`.
struct MovementDetail: Equatable {
    let id: Int
    let name: String
    let description: String
    /// Display-ready muscles ("Quads", "Glutes").
    let muscleGroups: [String]
    let videoURL: URL?
    var excluded: Bool
}

@MainActor
final class MovementDetailViewModel: ObservableObject {
    @Published private(set) var detail: MovementDetail?
    @Published private(set) var isLoading = true
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?

    let exerciseId: Int
    private let load: (Int) async throws -> MovementDetail?

    init(exerciseId: Int, load: @escaping (Int) async throws -> MovementDetail? = MovementDetailViewModel.liveLoad) {
        self.exerciseId = exerciseId
        self.load = load
    }

    func start() async {
        guard detail == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            detail = try await load(exerciseId)
        } catch {
            errorMessage = (error as? GraphQLCallError)?.message ?? "Couldn't load this movement."
        }
    }

    /// Runs the caller's mutation; true when it saved.
    func setExcluded(_ excluded: Bool, using save: (Int, Bool) async throws -> Void) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await save(exerciseId, excluded)
            detail?.excluded = excluded
            return true
        } catch {
            errorMessage = (error as? GraphQLCallError)?.message ?? "Couldn't update this movement. You may be offline."
            return false
        }
    }

    static func liveLoad(_ id: Int) async throws -> MovementDetail? {
        guard let movement = try await GraphQLCall.fetch(MovementQuery(id: id), operation: "Movement").movement else {
            return nil
        }
        return MovementDetail(
            id: movement.id,
            name: movement.name,
            description: movement.description,
            muscleGroups: movement.muscleGroups
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).capitalized }
                .filter { !$0.isEmpty },
            videoURL: movement.videoUrl.flatMap(URL.init(string:)),
            excluded: movement.excluded
        )
    }
}

struct MovementDetailView: View {
    /// Shown while the movement loads.
    let name: String
    /// Saves the exclusion (exerciseId, excluded); throws to show an error.
    let setExcluded: (Int, Bool) async throws -> Void
    /// After an exclusion saves: the page closes and the caller moves on.
    let onExcluded: () -> Void

    @StateObject private var viewModel: MovementDetailViewModel
    @Environment(\.dismiss) private var dismiss

    init(
        exerciseId: Int,
        name: String,
        setExcluded: @escaping (Int, Bool) async throws -> Void,
        onExcluded: @escaping () -> Void
    ) {
        self.name = name
        self.setExcluded = setExcluded
        self.onExcluded = onExcluded
        _viewModel = StateObject(wrappedValue: MovementDetailViewModel(exerciseId: exerciseId))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    media
                    if let detail = viewModel.detail {
                        if !detail.muscleGroups.isEmpty { muscleChips(detail.muscleGroups) }
                        if !detail.description.isEmpty {
                            Text(detail.description)
                                .font(.body)
                                .foregroundColor(Color("PrimaryText"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        excludeSection(detail)
                    } else if viewModel.isLoading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if viewModel.errorMessage == nil {
                        Text("This movement isn't available.")
                            .foregroundColor(Color("SecondaryText"))
                    }
                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
                .padding()
            }
            .background(Color("Background").ignoresSafeArea())
            .navigationTitle(viewModel.detail?.name ?? name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await viewModel.start() }
    }

    // MARK: - Video

    private let mediaAspectRatio: CGFloat = 3 / 2

    @ViewBuilder
    private var media: some View {
        if let source = viewModel.detail?.videoURL.flatMap(ExerciseVideoSource.init(url:)) {
            ExerciseVideoPlayer(source: source)
                .background(Color.black)
                .aspectRatio(mediaAspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityLabel("\(name) how-to video")
        } else {
            ZStack {
                Color("Surface2")
                VStack(spacing: 10) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 56))
                        .foregroundColor(Color("TertiaryText"))
                    Text(viewModel.isLoading ? " " : "How-to video coming soon")
                        .font(.subheadline)
                        .foregroundColor(Color("SecondaryText"))
                }
            }
            .aspectRatio(mediaAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(name) how-to video, coming soon")
        }
    }

    private func muscleChips(_ muscles: [String]) -> some View {
        WrappingLayout(spacing: 6) {
            ForEach(muscles, id: \.self) { muscle in
                Text(muscle)
                    .font(.caption.weight(.medium))
                    .foregroundColor(Color("PrimaryText"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color("Surface")))
                    .overlay(Capsule().stroke(Color("Border"), lineWidth: 1))
            }
        }
    }

    // MARK: - Exclude

    @ViewBuilder
    private func excludeSection(_ detail: MovementDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if detail.excluded {
                Label("You've excluded this movement", systemImage: "minus.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color("SecondaryText"))
                Button {
                    Task { _ = await viewModel.setExcluded(false, using: setExcluded) }
                } label: {
                    buttonLabel("Include it again", systemImage: "arrow.uturn.left")
                }
                .buttonStyle(.bordered)
            } else {
                Button(role: .destructive) {
                    Task {
                        if await viewModel.setExcluded(true, using: setExcluded) {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            dismiss()
                            onExcluded()
                        }
                    }
                } label: {
                    buttonLabel("Don't show me this movement", systemImage: "nosign")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("excludeMovement")
                Text("Workouts with it won't show up for you, and your trainer won't program it. You can bring it back from Skills.")
                    .font(.footnote)
                    .foregroundColor(Color("SecondaryText"))
            }
        }
        .disabled(viewModel.isSaving)
        .padding(.top, 8)
    }

    private func buttonLabel(_ title: String, systemImage: String) -> some View {
        HStack {
            if viewModel.isSaving { ProgressView() } else { Image(systemName: systemImage) }
            Text(title)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}
