//
//  SessionBlockView.swift
//  wodAI
//
//  One block of a session as the Workout page draws it: its letter (or a
//  check once done), its name, and its sets on a whiteboard or its WOD card.
//  Shared by the Workout page and the coach chat's workout preview, so a
//  preview looks like the session it will become.
//

import SwiftUI

struct SessionBlockView: View {
    let block: AssistantBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                letterBadge(block.letter, completed: block.isCompleted)
                Text(block.label)
                    .font(.headline)
                Spacer(minLength: 8)
                if block.isCompleted {
                    completedTag
                        .padding(.trailing, 10)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(block.isCompleted ? "Completed" : "")


            switch block.kind {
            case .strength(let workout):
                // A summary, not the StrengthWorkoutView itself: that's a full
                // screen (GeometryReader + List) with no natural height, so
                // inside this ScrollView it collapses to a scrollable sliver
                // and its nav title leaks into this page's bar. The full view
                // opens via blockLink's NavigationLink.
                whiteboard(AssistantFormatting.whiteboardLines(
                    workout.components
                        .sorted { $0.order < $1.order }
                        .map { WhiteboardSet(exercise: $0.exercise.name, reps: $0.reps, weight: $0.weight, rpe: $0.rpe) }
                ), completed: block.isCompleted)
            case .hiit(let workout):
                HIITWorkoutCard(format: workout.format, displayText: workout.displayText) {
                  
                }
            case .other:
                EmptyView()
            }
        }
        .background(Color.surface2)
        .animation(.spring(duration: 0.35), value: block.isCompleted)
    }
    

    /// The set list, drawn on the same card surface as the HIIT WOD card.
    /// A completed block keeps its sets fully readable (it's the record of
    /// what was lifted) and swaps the border for the success color.
    private func whiteboard(_ lines: [String], completed: Bool) -> some View {
        Text(lines.joined(separator: "\n"))
            .font(.system(.body, design: .monospaced))
            .foregroundColor(Color("PrimaryText"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color("Surface"))
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(completed ? Color("Success") : Color("Border"), lineWidth: completed ? 1.5 : 1)
            )
    }
    /// The block's letter, or a check once every component is done.
    private func letterBadge(_ label: String, completed: Bool) -> some View {
        ZStack {
            Circle()
                .fill(completed ? Color("Success") : Color.brandPrimary)
                .frame(width: 40, height: 40)
            if completed {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
                    .foregroundColor(.white)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Text(label)
                    .foregroundColor(Color.white)
                    .font(Font.body.monospacedDigit())
            }
        }
        .padding(10)
    }

    private var completedTag: some View {
        Label("Completed", systemImage: "checkmark.seal.fill")
            .font(.caption.weight(.semibold))
            .foregroundColor(Color("Success"))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color("Success").opacity(0.12)))
            .transition(.opacity)
    }
}
