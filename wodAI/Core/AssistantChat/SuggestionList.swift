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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                let enabled = tappable.contains(suggestion)
                HStack(spacing: 0) {
                    RailConnector(isLast: index == suggestions.count - 1)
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
        }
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
