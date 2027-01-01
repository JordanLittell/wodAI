//
//  MetconFeedView.swift
//  wodAI
//
//  The Workout page: the filter bar over one metcon at a time. Previous and
//  Next sit either side of Start (and swipes do the same). The bar holds
//  Format and Duration menus, a chip per "Has movement" pick (✕ removes it)
//  and "+ Movement", which opens a searchable list of movements
//  (MovementPickerSheet); chips wrap onto new lines (WrappingLayout) when
//  they don't fit on one. Until the menus' options are in, every control
//  shows as a placeholder of its own size, so the bar fills in at once; if
//  they can't load, "Retry filters" stands in for the menus. Next (beside
//  Start) or a swipe left moves on, a swipe right goes back. The card is
//  MetconView, so Start runs the timer and the completion screen as anywhere
//  else, and the bookmark saves it.
//

import SwiftUI

struct MetconFeedView: View {
    @StateObject private var viewModel: MetconFeedViewModel
    @State private var pickingMovement = false
    /// Opens the Equipment page, when the athlete's gym leaves nothing to show.
    private let onOpenEquipment: () -> Void

    init(onOpenEquipment: @escaping () -> Void = {}) {
        self.init(viewModel: MetconFeedViewModel(), onOpenEquipment: onOpenEquipment)
    }

    init(viewModel: @autoclosure @escaping () -> MetconFeedViewModel, onOpenEquipment: @escaping () -> Void = {}) {
        self.onOpenEquipment = onOpenEquipment
        self._viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .bottom) { excludedToast }
        .background(Color("Background").ignoresSafeArea())
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.start() }
        .sheet(isPresented: $pickingMovement) {
            MovementPickerSheet(search: viewModel.searchMovements) { movement in
                pickingMovement = false
                Task { await viewModel.addMovement(movement) }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .loading:
            ProgressView()
                .tint(Color("BrandPrimary"))
                .scaleEffect(1.3)
        case .showing:
            if let workout = viewModel.current {
                MetconView(
                    preloaded: workout,
                    analytics: viewModel.analyticsContext,
                    onPrevious: { viewModel.previous() },
                    canGoBack: viewModel.canGoBack,
                    onNext: { Task { await viewModel.next() } },
                    movementActions: MetconMovementActions(
                        setExcluded: viewModel.setMovementExcluded,
                        excluded: { id, name in
                            Task { await viewModel.movementExcluded(id, name: name) }
                        }
                    ),
                    onMissingEquipment: { piece in Task { await viewModel.removeEquipment(piece) } }
                )
                // A fresh view model per metcon.
                .id(workout.id)
                .simultaneousGesture(swipe)
            }
        case .empty where !viewModel.hasFilters:
            // Only the athlete's own limits are left to blame.
            message(
                icon: "dumbbell",
                title: "No metcons fit your gym",
                detail: "Check the equipment in your gym and the movements you've excluded in Skills.",
                action: ("Open Equipment", { onOpenEquipment() })
            )
        case .empty:
            message(
                icon: "line.3.horizontal.decrease.circle",
                title: "No metcons match",
                detail: "Try fewer filters.",
                action: ("Clear filters", { await viewModel.clearFilters() })
            )
        case .finished:
            message(
                icon: "checkmark.circle",
                title: "You've seen them all",
                detail: !viewModel.hasFilters
                    ? "Start over for a fresh shuffle."
                    : "Start over, or change the filters for more.",
                action: ("Start over", { await viewModel.restart() })
            )
            .simultaneousGesture(swipe)
        case .failed(let error):
            message(
                icon: "exclamationmark.triangle",
                title: "Couldn't load workouts",
                detail: error,
                action: ("Try again", { await viewModel.restart() })
            )
        }
    }

    // MARK: - Excluded toast

    /// "Thrusters excluded · Undo" after a movement page excludes one, or
    /// "Rower removed from your gym · Undo" after "I don't have this"; hides
    /// itself after a few seconds. A failed Undo says so in its place.
    @ViewBuilder
    private var excludedToast: some View {
        Group {
            if let movement = viewModel.lastExcluded {
                toast {
                    Text("\(movement.name) excluded")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color("PrimaryText"))
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Button("Undo") { Task { await viewModel.undoExclude() } }
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(Color("BrandPrimary"))
                        .accessibilityIdentifier("undoExcludeMovement")
                }
                .task(id: movement.id) {
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    withAnimation { viewModel.dismissExcludedToast() }
                }
            } else if let piece = viewModel.lastRemovedEquipment {
                toast {
                    Text("\(piece.name) removed from your gym")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color("PrimaryText"))
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Button("Undo") { Task { await viewModel.undoRemoveEquipment() } }
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(Color("BrandPrimary"))
                        .accessibilityIdentifier("undoRemoveEquipment")
                }
                .task(id: piece.id) {
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    withAnimation { viewModel.dismissEquipmentToast() }
                }
            } else if let error = viewModel.exclusionError {
                toast {
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(Color("PrimaryText"))
                    Spacer(minLength: 8)
                    Button("OK") { viewModel.exclusionError = nil }
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(Color("BrandPrimary"))
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: viewModel.lastExcluded)
        .animation(.easeInOut(duration: 0.25), value: viewModel.lastRemovedEquipment)
        .animation(.easeInOut(duration: 0.25), value: viewModel.exclusionError)
    }

    private func toast<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8, content: content)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color("Surface")))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color("Border"), lineWidth: 1))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
            .padding(.horizontal)
            .padding(.bottom, 96)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Horizontal only, so the card's own vertical scrolling is untouched.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 80, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                if dx < 0 {
                    Task { await viewModel.next() }
                } else {
                    viewModel.previous()
                }
            }
    }

    // MARK: - Filter bar

    private var filterBar: some View {
        WrappingLayout(spacing: 8) {
            switch viewModel.filterBarState {
            case .loading:
                // Every control as a placeholder of its own size, so the bar
                // keeps its shape and fills in at once.
                ForEach(FilterDimension.allCases) { dimension in
                    filterChipLabel(icon: dimension.icon, title: dimension.title, trailing: "chevron.down")
                }
                ForEach(viewModel.movements) { movement in
                    movementChip(movement)
                }
                addMovementLabel
            case .ready:
                ForEach(FilterDimension.allCases) { dimension in
                    if let options = viewModel.filterOptions[dimension] {
                        filterMenu(dimension, options: options)
                    }
                }
                ForEach(viewModel.movements) { movement in
                    movementChip(movement)
                }
                addMovementButton
            case .unavailable:
                retryFiltersButton
                ForEach(viewModel.movements) { movement in
                    movementChip(movement)
                }
                addMovementButton
            }
            if viewModel.hasFilters {
                Button {
                    Task { await viewModel.clearFilters() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Color("SecondaryText"))
                }
                .accessibilityLabel("Clear filters")
                .frame(height: 34)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("Background"))
    }

    /// A menu chip's look with nothing selected; the loading placeholder.
    private func filterChipLabel(icon: String, title: String, trailing: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
            Image(systemName: trailing)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundColor(Color("PrimaryText"))
        .background(Capsule().fill(Color("Surface")))
        .overlay(Capsule().stroke(Color("Border"), lineWidth: 1))
        .redacted(reason: .placeholder)
        .accessibilityLabel("\(title) filter, loading")
        .accessibilityIdentifier("filterLoading-\(title)")
    }

    /// "+ Movement" while the bar loads: same size, not tappable yet.
    private var addMovementLabel: some View {
        addMovementContent
            .redacted(reason: .placeholder)
            .accessibilityLabel("Movement filter, loading")
            .accessibilityIdentifier("filterLoading-Movement")
    }

    /// Format and Duration couldn't load: one chip tries again.
    private var retryFiltersButton: some View {
        Button {
            Task { await viewModel.retryFilters() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                Text("Retry filters")
                    .font(.subheadline)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(Color("SecondaryText"))
            .background(Capsule().fill(Color("Surface")))
            .overlay(Capsule().stroke(Color("Border"), lineWidth: 1))
        }
        .accessibilityLabel("Filters couldn't load. Retry")
        .accessibilityIdentifier("retryFilters")
    }

    /// A "Has movement" pick; tapping it (or its ✕) removes it.
    private func movementChip(_ movement: FeedMovement) -> some View {
        Button {
            Task { await viewModel.removeMovement(movement) }
        } label: {
            HStack(spacing: 6) {
                Text(movement.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // A long name can't outgrow the line.
                    .frame(maxWidth: 220)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(Color("BrandPrimary"))
            .background(Capsule().fill(Color("BrandPrimary").opacity(0.12)))
        }
        .accessibilityLabel("\(movement.name), remove")
        .accessibilityIdentifier("movementChip-\(movement.name)")
    }

    private var addMovementContent: some View {
        HStack(spacing: 4) {
            Image(systemName: "plus")
                .font(.caption.weight(.bold))
            Text("Movement")
                .font(.subheadline)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundColor(Color("PrimaryText"))
        .background(Capsule().fill(Color("Surface")))
        .overlay(Capsule().stroke(Color("Border"), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    private var addMovementButton: some View {
        Button {
            pickingMovement = true
        } label: {
            addMovementContent
        }
        .accessibilityLabel("Add movement filter")
        .accessibilityIdentifier("addMovementFilter")
    }

    private func filterMenu(_ dimension: FilterDimension, options: [ResolvedFilterOption]) -> some View {
        let selected = viewModel.filterSelection[dimension]
        return Menu {
            Picker(dimension.title, selection: Binding(
                get: { selected },
                set: { option in Task { await viewModel.setFilter(dimension, to: option) } }
            )) {
                Text("Any").tag(ResolvedFilterOption?.none)
                ForEach(options) { option in
                    Text(option.label).tag(Optional(option))
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: dimension.icon)
                    .font(.caption)
                Text(selected?.chipLabel ?? dimension.title)
                    .font(.subheadline.weight(selected == nil ? .regular : .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(selected == nil ? Color("PrimaryText") : Color("BrandPrimary"))
            .background(
                Capsule().fill(selected == nil ? Color("Surface") : Color("BrandPrimary").opacity(0.12))
            )
            .overlay(Capsule().stroke(selected == nil ? Color("Border") : Color.clear, lineWidth: 1))
        }
        .accessibilityIdentifier("filter-\(dimension.rawValue)")
    }

    // MARK: - Messages

    private func message(
        icon: String,
        title: String,
        detail: String,
        action: (label: String, run: () async -> Void)
    ) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundColor(Color("TertiaryText"))
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundColor(Color("PrimaryText"))
            Text(detail)
                .font(.subheadline)
                .foregroundColor(Color("SecondaryText"))
                .multilineTextAlignment(.center)
            Button(action.label) { Task { await action.run() } }
                .font(.headline)
                .foregroundColor(Color("BrandPrimary"))
                .padding(.top, 4)
        }
        .padding(32)
    }
}

#Preview("Feed") {
    NavigationStack {
        MetconFeedView(viewModel: MetconFeedViewModel(api: .fixtures, track: { _ in }))
    }
}

/// "+ Movement": movements in the workouts the other filters leave, most
/// common first, searchable by name. Tapping one adds it to the filters.
struct MovementPickerSheet: View {
    let search: (String) async throws -> [FeedMovement]
    let onPick: (FeedMovement) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [FeedMovement] = []
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List(results) { movement in
                Button {
                    onPick(movement)
                } label: {
                    HStack {
                        Text(movement.name)
                            .foregroundColor(Color("PrimaryText"))
                        Spacer()
                        if let count = movement.count {
                            Text(count == 1 ? "1 workout" : "\(count) workouts")
                                .font(.caption)
                                .foregroundColor(Color("SecondaryText"))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("movementOption-\(movement.name)")
            }
            .listStyle(.plain)
            .overlay {
                if isLoading && results.isEmpty {
                    ProgressView()
                } else if failed {
                    ContentUnavailableView("Couldn't load movements", systemImage: "exclamationmark.triangle",
                                           description: Text("Check your connection and try again."))
                } else if results.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("No movements to add", systemImage: "figure.strengthtraining.functional",
                                               description: Text("No other movement appears in these workouts."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search movements")
            .navigationTitle("Has movement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            // Re-runs on every keystroke; the pause lets typing settle first.
            .task(id: query) {
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
                guard !Task.isCancelled else { return }
                isLoading = true
                do {
                    let found = try await search(query)
                    guard !Task.isCancelled else { return }
                    results = found
                    failed = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
                isLoading = false
            }
        }
        .presentationDetents([.large])
    }
}
