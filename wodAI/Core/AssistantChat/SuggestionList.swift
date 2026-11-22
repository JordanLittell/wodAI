//
//  SuggestionList.swift
//  wodAI
//

import SwiftUI

/// The options, lettered A, B, C… and hanging off a rail like a list.
/// Options of an answered turn stay visible, in quiet colors (fading them out
/// left them unreadable in dark mode).
struct SuggestionList: View {
    let suggestions: [ChatSuggestion]
    let tappable: [ChatSuggestion]
    let onTap: (ChatSuggestion) -> Void
    /// Set when the list ends with "Something else": what the athlete typed.
    var onCustomAnswer: ((String) -> Void)? = nil

    @State private var isWriting = false
    @State private var custom = ""
    @FocusState private var customFocused: Bool

    /// Whether this list can still be answered (it's the latest turn's).
    private var isLive: Bool { suggestions.contains(where: tappable.contains) }
    private var rowCount: Int { suggestions.count + (onCustomAnswer == nil ? 0 : 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                let enabled = tappable.contains(suggestion) && !isWriting
                HStack(spacing: 0) {
                    RailConnector(isLast: index == rowCount - 1)
                        .stroke(Color("Border"), lineWidth: 2)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    Button { onTap(suggestion) } label: {
                        SuggestionRow(letter: ChatSuggestion.optionLetter(at: index), label: suggestion.label, enabled: enabled)
                    }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                    .accessibilityLabel(suggestion.label)
                    .padding(.vertical, 5)
                }
            }
            if let onCustomAnswer {
                HStack(spacing: 0) {
                    RailConnector(isLast: true)
                        .stroke(Color("Border"), lineWidth: 2)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    customRow(onCustomAnswer)
                        .padding(.vertical, 5)
                }
            }
        }
        .onChange(of: isLive) { _, live in if !live { isWriting = false } }
    }

    /// "Something else": tapped, it becomes a field to type their own answer.
    @ViewBuilder
    private func customRow(_ send: @escaping (String) -> Void) -> some View {
        let letter = ChatSuggestion.optionLetter(at: suggestions.count)
        if isWriting && isLive {
            HStack(spacing: 10) {
                SuggestionLetter(letter: letter, enabled: true)
                TextField("Tell your coach…", text: $custom, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.subheadline)
                    .focused($customFocused)
                    .submitLabel(.send)
                    .onSubmit { submit(send) }
                Button { submit(send) } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 26))
                        .foregroundColor(Color.brandPrimary)
                }
                .disabled(custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
            }
            .suggestionCard(enabled: true)
            .onAppear { customFocused = true }
        } else {
            Button {
                isWriting = true
            } label: {
                HStack(spacing: 10) {
                    SuggestionLetter(letter: letter, enabled: isLive)
                    Text("Something else")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(isLive ? Color.brandPrimary : Color("SecondaryText"))
                    Spacer(minLength: 0)
                    Image(systemName: "square.and.pencil")
                        .font(.subheadline)
                        .foregroundColor(isLive ? Color.brandPrimary : Color("SecondaryText"))
                }
                .suggestionCard(enabled: isLive)
            }
            .buttonStyle(.plain)
            .disabled(!isLive)
            .accessibilityLabel("Something else")
            .accessibilityHint("Type your own answer")
        }
    }

    private func submit(_ send: (String) -> Void) {
        let text = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        send(text)
        custom = ""
        isWriting = false
    }
}

/// One lettered option.
struct SuggestionRow: View {
    let letter: String
    let label: String
    let enabled: Bool

    var body: some View {
        HStack(spacing: 10) {
            SuggestionLetter(letter: letter, enabled: enabled)
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(enabled ? Color.brandPrimary : Color("SecondaryText"))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .suggestionCard(enabled: enabled)
    }
}

/// An option's letter badge.
struct SuggestionLetter: View {
    let letter: String
    let enabled: Bool

    var body: some View {
        Text(letter)
            .font(.subheadline.weight(.bold))
            .foregroundColor(enabled ? .white : Color("SecondaryText"))
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 7).fill(enabled ? Color.brandPrimary : Color("Background")))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color("Border"), lineWidth: enabled ? 0 : 1))
            .accessibilityHidden(true)
    }
}

extension View {
    /// The card an option sits on.
    func suggestionCard(enabled: Bool) -> some View {
        self
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color("Surface")))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(enabled ? Color.brandPrimary.opacity(0.6) : Color("Border"), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// One option's piece of the rail: the line down the left, and a tick across
/// to the option. The last option's line stops at its tick.
struct RailConnector: Shape {
    let isLast: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.minX + 4
        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: isLast ? rect.midY : rect.maxY))
        path.move(to: CGPoint(x: x, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
