//
//  WorkoutPreviewCard.swift
//  wodAI
//
//  A workout preview in the coach chat: the session the coach wrote, block by
//  block (A, B, C…) as the Workout page will draw it, with Accept and Change
//  something once it's whole. A preview a revision replaced folds to one line.
//

import SwiftUI

struct WorkoutPreviewCard: View {
    let preview: ChatPreview
    /// Nil until the session's header streams in.
    let session: AssistantSession?
    /// Whether Accept and Change something can be used now.
    let isActionable: Bool
    let onAccept: () -> Void
    let onChange: () -> Void

    var body: some View {
        if preview.state == .superseded {
            Label(preview.revision == 0 ? "First preview, since revised" : "Revision \(preview.revision), since revised", systemImage: "arrow.uturn.forward")
                .font(.footnote)
                .foregroundColor(Color("SecondaryText"))
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let session {
                ForEach(session.blocks) { block in
                    SessionBlockView(block: block)
                }
            }
            if preview.state == .streaming {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(session?.blocks.isEmpty == false ? "Writing the next block…" : "Writing your workout…")
                        .font(.subheadline)
                        .foregroundColor(Color("SecondaryText"))
                }
            } else {
                actions
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.surface2))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color("Border"), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workout preview")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(preview.revision == 0 ? "PREVIEW" : "REVISION \(preview.revision)")
                .font(.caption.weight(.semibold))
                .foregroundColor(Color.brandPrimary)
            if let session {
                Text(session.name)
                    .font(.title3.weight(.bold))
                    .foregroundColor(Color("PrimaryText"))
                if !session.description.isEmpty {
                    Text(session.description)
                        .font(.subheadline)
                        .foregroundColor(Color("SecondaryText"))
                }
            }
        }
    }

    private var isAccepting: Bool {
        if case .accepting = preview.state { return true }
        return false
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button(action: onAccept) {
                HStack(spacing: 6) {
                    if isAccepting { ProgressView().tint(.white) }
                    Text(isAccepting ? "Saving…" : "Accept")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color.brandPrimary))
            }
            .accessibilityIdentifier("preview-accept")
            Button(action: onChange) {
                Text("Change something")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color.brandPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().stroke(Color.brandPrimary, lineWidth: 1.5))
            }
            .accessibilityIdentifier("preview-change")
        }
        .buttonStyle(.plain)
        .disabled(!isActionable)
        .opacity(isActionable || isAccepting ? 1 : 0.5)
    }
}
