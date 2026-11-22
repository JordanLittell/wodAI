//
//  ChatAnswerView.swift
//  wodAI
//
//  The one place a trainer message's controls are drawn: each `ChatAnswer`
//  maps to its view here. Widgets answer with plain text (`onAnswer`), which
//  the chat posts as the athlete's message; lettered options are tapped.
//

import SwiftUI

struct ChatAnswerView: View {
    let answer: ChatAnswer
    /// The suggestions that can still be used; empty for older turns.
    let tappable: [ChatSuggestion]
    let onTap: (ChatSuggestion) -> Void
    /// A widget's answer: what it was (for analytics) and the message to send.
    let onAnswer: (_ option: String, _ text: String) -> Void

    var body: some View {
        switch answer {
        case let .options(suggestions, allowCustomAnswer):
            SuggestionList(
                suggestions: suggestions,
                tappable: tappable,
                onTap: onTap,
                onCustomAnswer: allowCustomAnswer ? { text in onAnswer("something_else", text) } : nil
            )
        case let .pickDays(suggestion, dates):
            DayPicker(dates: dates, enabled: tappable.contains(suggestion)) { picked in
                onAnswer("pick_days", ChatTranscript.pickedDaysMessage(picked))
            }
        case let .pickDuration(suggestion, range):
            DurationPicker(range: range, enabled: tappable.contains(suggestion)) { minutes in
                onAnswer("pick_duration", ChatTranscript.pickedDurationMessage(minutes: minutes))
            }
        }
    }
}
