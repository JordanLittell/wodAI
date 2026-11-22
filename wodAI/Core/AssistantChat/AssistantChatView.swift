//
//  AssistantChatView.swift
//  wodAI
//
//  The trainer chat, full screen over the Workout page (which hides its
//  navigation bar meanwhile). Close it with ✕ or by swiping the header down.
//

import SwiftUI

struct AssistantChatView: View {
    @ObservedObject var viewModel: AssistantChatViewModel
    /// Buttons to the left of the message field, set by the Workout page.
    var leadingAccessories: [ChatBarAccessory] = []
    let onClose: () -> Void

    @State private var dragOffset: CGFloat = 0
    /// Focused by a preview's "Change something", so the athlete can type
    /// what to change.
    @FocusState private var messageFieldFocused: Bool
    /// Accessories whose hint is showing, read once when the chat opens.
    @State private var hinted: Set<String> = []
    private let hints = ChatBarHints()

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            messages
            if viewModel.canType {
                accessoryHint
                inputBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Background").ignoresSafeArea())
        .offset(y: dragOffset)
        .transition(.move(edge: .bottom))
        .task { await viewModel.load() }
        .onAppear { hinted = Set(leadingAccessories.filter(hints.shows).map(\.id)) }
        // Closing stops the trainer's reply; reopening can retry it.
        .onDisappear { viewModel.cancelTurn() }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Capsule()
                .fill(Color("Border"))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
            HStack {
                Text("Coach")
                    .font(.headline)
                    .foregroundColor(Color("PrimaryText"))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundColor(Color("SecondaryText"))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Close assistant")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .contentShape(Rectangle())
        .gesture(closeDrag)
    }

    /// Pulling the header down past a third of the way, or flicking it, closes.
    private var closeDrag: some Gesture {
        DragGesture()
            .onChanged { value in dragOffset = max(0, value.translation.height) }
            .onEnded { value in
                if value.translation.height > 160 || value.predictedEndTranslation.height > 400 {
                    onClose()
                } else {
                    withAnimation(.spring(duration: 0.3)) { dragOffset = 0 }
                }
            }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(viewModel.transcript.messages) { message in
                        ChatMessageRow(
                            message: message,
                            tappable: tappable(for: message),
                            onTap: viewModel.tap,
                            onAnswer: viewModel.answer,
                            onRetry: retry(for: message),
                            previewSession: viewModel.previewSessions[message.id],
                            previewActionable: previewActionable(message),
                            onAccept: viewModel.accept,
                            onChange: viewModel.askForChanges
                        )
                        .id(message.id)
                    }
                    if viewModel.transcript.isAwaitingTrainer, viewModel.transcript.messages.last?.author == .athlete {
                        TypingIndicator()
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(Self.bottomId)
                }
                .padding(16)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            // Follows the reply as it streams in, and its options as they
            // arrive. Only a new message animates, so streaming doesn't stutter.
            .onChange(of: bottomKey) { old, new in
                if old.messageCount != new.messageCount {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomId, anchor: .bottom) }
                } else {
                    proxy.scrollTo(Self.bottomId, anchor: .bottom)
                }
            }
        }
    }

    private static let bottomId = "bottom"

    /// Changes whenever the bottom of the transcript moves.
    private struct BottomKey: Equatable {
        let messageCount: Int
        let lastTextLength: Int
        let lastSuggestionCount: Int
        let awaitingTrainer: Bool
        /// A preview's blocks arrive in the view model, not the transcript.
        let lastPreviewBlockCount: Int
        let lastPreview: ChatPreview?
    }

    private var bottomKey: BottomKey {
        let transcript = viewModel.transcript
        return BottomKey(
            messageCount: transcript.messages.count,
            lastTextLength: transcript.messages.last?.text.count ?? 0,
            lastSuggestionCount: transcript.messages.last?.suggestions.count ?? 0,
            awaitingTrainer: transcript.isAwaitingTrainer,
            lastPreviewBlockCount: transcript.messages.last.flatMap { viewModel.previewSessions[$0.id]?.blocks.count } ?? 0,
            lastPreview: transcript.messages.last?.preview
        )
    }

    /// Only the current preview can be accepted or changed, and only while
    /// nothing else is going on.
    private func previewActionable(_ message: ChatMessage) -> Bool {
        message.id == viewModel.transcript.currentPreview?.id && viewModel.transcript.canSend
    }

    /// Only the latest message, when it's an error, offers Try again.
    private func retry(for message: ChatMessage) -> (() -> Void)? {
        guard message.isError, message.id == viewModel.transcript.messages.last?.id else { return nil }
        return { viewModel.retry() }
    }

    /// Only the latest message's suggestions can be tapped.
    private func tappable(for message: ChatMessage) -> [ChatSuggestion] {
        message.id == viewModel.transcript.messages.last?.id ? viewModel.transcript.tappableSuggestions : []
    }

    /// The first accessory's hint, as a callout over the bar pointing down at
    /// its button, until it's used or dismissed.
    @ViewBuilder
    private var accessoryHint: some View {
        if let accessory = leadingAccessories.first(where: { hinted.contains($0.id) }), let hint = accessory.hint {
            HStack(spacing: 10) {
                Image(systemName: accessory.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color.brandPrimary)
                Text(hint)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color("PrimaryText"))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { withAnimation { dismissHint(accessory) } } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(Color("SecondaryText"))
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Dismiss tip")
            }
            .padding(.leading, 12)
            .padding(.trailing, 4)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color("Surface")))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.brandPrimary.opacity(0.6), lineWidth: 1))
            .overlay(alignment: .bottomLeading) {
                // Points at the button below.
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Color.brandPrimary.opacity(0.6))
                    .offset(x: 14, y: 9)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .accessibilityElement(children: .combine)
        }
    }

    private func dismissHint(_ accessory: ChatBarAccessory) {
        guard hinted.contains(accessory.id) else { return }
        hints.markSeen(accessory)
        hinted.remove(accessory.id)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(leadingAccessories) { accessory in
                Button {
                    dismissHint(accessory)
                    accessory.action()
                } label: {
                    Image(systemName: accessory.systemImage)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color.brandPrimary)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color("Surface")))
                        .overlay(Circle().stroke(Color("Border"), lineWidth: 1))
                }
                .accessibilityLabel(accessory.accessibilityLabel)
            }
            TextField(viewModel.transcript.currentPreview == nil ? "Message your coach…" : "Tell your coach what to change…", text: $viewModel.draft, axis: .vertical)
                .focused($messageFieldFocused)
                .onChange(of: viewModel.changeRequest) { messageFieldFocused = true }
                .lineLimit(1...5)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color("Surface")))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color("Border"), lineWidth: 1))
            Button(action: viewModel.send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(Color.brandPrimary)
            }
            .disabled(!viewModel.canSendDraft)
            .opacity(viewModel.canSendDraft ? 1 : 0.4)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct ChatMessageRow: View {
    let message: ChatMessage
    /// The suggestions that can still be tapped; empty for older turns.
    let tappable: [ChatSuggestion]
    let onTap: (ChatSuggestion) -> Void
    let onAnswer: (_ option: String, _ text: String) -> Void
    /// Offered under the latest message when it's an error.
    var onRetry: (() -> Void)? = nil
    /// For a preview: its blocks so far, and whether it can be acted on.
    var previewSession: AssistantSession? = nil
    var previewActionable = false
    var onAccept: () -> Void = {}
    var onChange: () -> Void = {}

    var body: some View {
        VStack(alignment: message.author == .athlete ? .trailing : .leading, spacing: 8) {
            if let preview = message.preview {
                // The card stands in for the text (the server's preview
                // message, kept for the coach).
                WorkoutPreviewCard(
                    preview: preview,
                    session: previewSession,
                    isActionable: previewActionable,
                    onAccept: onAccept,
                    onChange: onChange
                )
            } else if !message.text.isEmpty {
                Text(message.text)
                    .font(.body)
                    .foregroundColor(message.author == .athlete ? .white : Color("PrimaryText"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(message.author == .athlete ? Color.brandPrimary : Color("Surface"))
                    )
                    .overlay {
                        if message.isError {
                            RoundedRectangle(cornerRadius: 18).stroke(Color.red.opacity(0.5), lineWidth: 1)
                        }
                    }
            }
            ForEach(message.answers) { answer in
                ChatAnswerView(answer: answer, tappable: tappable, onTap: onTap, onAnswer: onAnswer)
            }
            if message.isError, let onRetry {
                Button(action: onRetry) {
                    Label("Try again", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color.brandPrimary)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.author == .athlete ? .trailing : .leading)
        .padding(message.author == .athlete ? .leading : .trailing, message.preview == nil ? 40 : 0)
    }
}

private struct TypingIndicator: View {
    @State private var phase = 0

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Color("SecondaryText"))
                    .frame(width: 7, height: 7)
                    .opacity(phase == index ? 1 : 0.35)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color("Surface")))
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                phase = (phase + 1) % 3
            }
        }
        .accessibilityLabel("Your coach is typing")
    }
}

#Preview {
    let viewModel = AssistantChatViewModel(loadGreeting: {
        ChatGreeting(text: "Hey Jordan, how can I help you today?", suggestions: [
            ChatSuggestion(id: "program_week", label: "Program My Week", action: .reply),
            ChatSuggestion(id: "write_today", label: "Write Workout for Today", action: .reply),
        ])
    })
    ZStack {
        Color("Background").ignoresSafeArea()
        AssistantChatView(viewModel: viewModel, leadingAccessories: [.whiteboardCamera {}]) {}
    }
}
