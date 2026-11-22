//
//  ChatTranscript.swift
//  wodAI
//
//  The trainer chat as the athlete sees it, and the rules for what they can
//  tap or send when. Apollo-free: the view model maps the backend's
//  assistantGreeting / assistantTurn into these types.
//

import Foundation

/// An option under a trainer message (the backend's `AssistantSuggestion`).
struct ChatSuggestion: Identifiable, Equatable {
    enum Action: Equatable {
        /// Post the label as the athlete's message.
        case reply
        case openWhiteboardScanner
        /// Stopgap: today's Create with AI sheet, until Write Workout for
        /// Today runs in the chat.
        case openCreateSheet
        /// Program My Week: pick any of these days ("YYYY-MM-DD"); the picked
        /// ones go back as the athlete's message.
        case pickDays([String])
        /// Write Workout for Today: how much time they have, on a slider; the
        /// chosen time goes back in words as the athlete's message.
        case pickDuration(ChatDurationRange)
        /// One this version of the app doesn't know. Never shown, so the
        /// server can add actions without breaking released apps.
        case unsupported(String)

        init(serverValue: String, payload: String? = nil) {
            switch serverValue {
            case "REPLY": self = .reply
            case "OPEN_WHITEBOARD_SCANNER": self = .openWhiteboardScanner
            case "OPEN_CREATE_SHEET": self = .openCreateSheet
            case "PICK_DAYS":
                // `{"dates": [...]}`; a picker with nothing to pick is hidden.
                struct Days: Decodable { let dates: [String] }
                let days = payload.flatMap { try? JSONDecoder().decode(Days.self, from: Data($0.utf8)) }
                if let dates = days?.dates, !dates.isEmpty {
                    self = .pickDays(dates)
                } else {
                    self = .unsupported(serverValue)
                }
            case "PICK_DURATION":
                // `{"minMinutes", "maxMinutes", "stepMinutes", "defaultMinutes"}`;
                // a range that can't be drawn is hidden.
                let range = payload.flatMap { try? JSONDecoder().decode(ChatDurationRange.self, from: Data($0.utf8)) }
                if let range, range.isValid {
                    self = .pickDuration(range)
                } else {
                    self = .unsupported(serverValue)
                }
            default: self = .unsupported(serverValue)
            }
        }
    }

    /// The flow it starts ("whiteboard", "program_week", …); sent back with
    /// each turn.
    let id: String
    let label: String
    let action: Action
    var payload: String? = nil

    var isSupported: Bool {
        if case .unsupported = action { return false }
        return true
    }

    /// Shown as a lettered option (as opposed to a widget).
    var isOption: Bool {
        switch action {
        case .reply, .openWhiteboardScanner, .openCreateSheet: return true
        case .pickDays, .pickDuration, .unsupported: return false
        }
    }

    /// The days a day picker offers; nil for any other suggestion.
    var pickableDates: [String]? {
        if case let .pickDays(dates) = action { return dates }
        return nil
    }

    /// The letter an option is listed under: "A" for the first, "B" for the
    /// second, and so on.
    static func optionLetter(at index: Int) -> String {
        String(UnicodeScalar(UInt8(ascii: "A") + UInt8(index)))
    }
}

/// How the athlete can answer a trainer message, one control each: lettered
/// options to tap, or a widget the server asked for (a day picker, …). Every
/// control answers the same way, with a plain athlete message. A new widget
/// is a case here, its decoding in `ChatSuggestion.Action`, and one view in
/// `ChatAnswerView`.
enum ChatAnswer: Equatable, Identifiable {
    /// Lettered options; a tap runs the suggestion's action. With
    /// `allowCustomAnswer`, a last "Something else" option lets the athlete
    /// type their own answer.
    case options([ChatSuggestion], allowCustomAnswer: Bool)
    /// Program My Week: pick any of these days.
    case pickDays(ChatSuggestion, dates: [String])
    /// Write Workout for Today: how much time they have.
    case pickDuration(ChatSuggestion, range: ChatDurationRange)

    var id: String {
        switch self {
        case let .options(suggestions, _): return "options-" + suggestions.map(\.id).joined(separator: ",")
        case let .pickDays(suggestion, _), let .pickDuration(suggestion, _): return suggestion.id
        }
    }
}

/// What a duration slider offers (the server's PICK_DURATION payload).
struct ChatDurationRange: Equatable, Decodable {
    let minMinutes: Int
    let maxMinutes: Int
    let stepMinutes: Int
    let defaultMinutes: Int

    var isValid: Bool {
        minMinutes > 0 && stepMinutes > 0 && maxMinutes > minMinutes && (minMinutes...maxMinutes).contains(defaultMinutes)
    }

    /// A value on the slider's steps, within the range.
    func snapped(_ minutes: Double) -> Int {
        let stepped = Int((minutes / Double(stepMinutes)).rounded()) * stepMinutes
        return min(maxMinutes, max(minMinutes, stepped))
    }
}

/// A workout preview the coach shows in the chat (the backend's
/// workoutPreview). Its blocks live in the view model; this is where it
/// stands.
struct ChatPreview: Equatable {
    enum State: Equatable {
        /// Blocks are still arriving.
        case streaming
        /// Whole: it can be accepted or changed.
        case ready(draftId: String)
        /// Accept was tapped; waiting on the server.
        case accepting(draftId: String)
        /// A revision replaced it.
        case superseded
    }

    var state: State
    /// 0 for the first preview, then 1, 2… per revision.
    var revision: Int

    var draftId: String? {
        switch state {
        case let .ready(id), let .accepting(id): return id
        case .streaming, .superseded: return nil
        }
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Author: Equatable { case trainer, athlete }

    let id: UUID
    let author: Author
    var text: String
    /// Only supported suggestions are kept.
    var suggestions: [ChatSuggestion] = []
    /// Set once one of `suggestions` is used, or the athlete answers another
    /// way: they stay on screen but can't be tapped again.
    var answered = false
    /// A trainer message that is an error; the view offers Retry.
    var isError = false
    /// Its options end with "Something else" (the server says so for the
    /// trainer's generated replies; never for the greeting).
    var allowsCustomAnswer = false
    /// A trainer message that is a workout preview. Its `text` is the
    /// server's preview message once it's whole (empty while streaming, so
    /// it isn't sent), which tells the coach a preview is showing.
    var preview: ChatPreview? = nil

    /// The controls under this message, in order: the plain options first,
    /// then each widget.
    var answers: [ChatAnswer] {
        var answers: [ChatAnswer] = []
        let options = suggestions.filter { $0.isOption }
        if !options.isEmpty { answers.append(.options(options, allowCustomAnswer: allowsCustomAnswer)) }
        for suggestion in suggestions {
            switch suggestion.action {
            case let .pickDays(dates): answers.append(.pickDays(suggestion, dates: dates))
            case let .pickDuration(range): answers.append(.pickDuration(suggestion, range: range))
            case .reply, .openWhiteboardScanner, .openCreateSheet, .unsupported: break
            }
        }
        return answers
    }

    init(id: UUID = UUID(), author: Author, text: String, suggestions: [ChatSuggestion] = []) {
        self.id = id
        self.author = author
        self.text = text
        self.suggestions = suggestions.filter(\.isSupported)
    }
}

struct ChatTranscript: Equatable {
    private(set) var messages: [ChatMessage]
    /// The option the athlete started from, sent with each turn.
    private(set) var flow: String?
    /// While the trainer is answering nothing can be tapped or sent.
    private(set) var isAwaitingTrainer = false
    /// While a preview streams in or is being saved, nothing can be sent.
    private(set) var isBusyWithPreview = false

    init(greeting: String, suggestions: [ChatSuggestion]) {
        messages = [ChatMessage(author: .trainer, text: greeting, suggestions: suggestions)]
    }

    /// Shown at once when the chat opens, before the server's greeting
    /// arrives (or if it never does). Mirrors the backend's default.
    static func bundled(firstName: String?) -> ChatTranscript {
        ChatTranscript(greeting: greetingText(firstName: firstName), suggestions: [
            ChatSuggestion(id: "program_week", label: "Program My Week", action: .reply),
            ChatSuggestion(id: "write_today", label: "Write Workout for Today", action: .reply),
        ])
    }

    /// "Hey Jordan, how can I help you today?", or no name when there's none
    /// (Apple sign-ins can store an empty string).
    static func greetingText(firstName: String?) -> String {
        let name = firstName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Hey, how can I help you today?" : "Hey \(name), how can I help you today?"
    }

    /// Swaps in the server's greeting, unless the athlete has already started.
    mutating func replaceGreeting(text: String, suggestions: [ChatSuggestion]) {
        guard messages.count == 1, !messages[0].answered else { return }
        messages[0] = ChatMessage(id: messages[0].id, author: .trainer, text: text, suggestions: suggestions)
    }

    // MARK: Athlete

    /// The suggestions the athlete can tap now: the last message's, if it's
    /// the trainer's and not yet answered.
    var tappableSuggestions: [ChatSuggestion] {
        guard !isAwaitingTrainer, !isBusyWithPreview, let last = messages.last, last.author == .trainer, !last.answered else { return [] }
        return last.suggestions
    }

    var canSend: Bool { !isAwaitingTrainer && !isBusyWithPreview }

    /// Taps a suggestion. Returns it when the tap counts, so the caller runs
    /// its action; nil when it doesn't (an older turn's, or a second tap).
    /// A reply is posted as the athlete's message.
    @discardableResult
    mutating func tap(_ suggestionID: String) -> ChatSuggestion? {
        guard let suggestion = tappableSuggestions.first(where: { $0.id == suggestionID }) else { return nil }
        markLastAnswered()
        if flow == nil, messages.count == 1 { flow = suggestion.id }
        if suggestion.action == .reply {
            messages.append(ChatMessage(author: .athlete, text: suggestion.label))
            isAwaitingTrainer = true
        }
        return suggestion
    }

    /// Sends what the athlete typed. False when there's nothing to send or
    /// the trainer is still answering.
    @discardableResult
    mutating func send(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend, !trimmed.isEmpty else { return false }
        markLastAnswered()
        messages.append(ChatMessage(author: .athlete, text: trimmed))
        isAwaitingTrainer = true
        return true
    }

    // MARK: Trainer

    /// The next piece of the trainer's reply, started on the first piece.
    mutating func appendTrainerText(_ delta: String) {
        guard isAwaitingTrainer else { return }
        if let last = messages.indices.last, messages[last].author == .trainer, !messages[last].isError {
            messages[last].text += delta
        } else {
            messages.append(ChatMessage(author: .trainer, text: delta))
        }
    }

    mutating func setTrainerSuggestions(_ suggestions: [ChatSuggestion], allowCustomAnswer: Bool = false) {
        guard isAwaitingTrainer else { return }
        if messages.last?.author != .trainer { appendTrainerText("") }
        messages[messages.count - 1].suggestions = suggestions.filter(\.isSupported)
        messages[messages.count - 1].allowsCustomAnswer = allowCustomAnswer
    }

    /// Ends the turn. `text` is the whole reply as the server saw it; when
    /// given it replaces what was streamed, so a delta lost or repeated on a
    /// reconnect doesn't stay on screen.
    mutating func finishTrainerReply(text: String? = nil) {
        guard isAwaitingTrainer else { return }
        if let text, !text.isEmpty {
            // While awaiting, a trainer message last is this turn's reply.
            if let last = messages.indices.last, messages[last].author == .trainer {
                messages[last].text = text
            } else {
                appendTrainerText(text)
            }
        }
        isAwaitingTrainer = false
    }

    /// Ends the turn with an error message from the trainer. A reply that was
    /// partly streamed stays.
    mutating func failTrainerReply(_ message: String) {
        guard isAwaitingTrainer else { return }
        var error = ChatMessage(author: .trainer, text: message)
        error.isError = true
        messages.append(error)
        isAwaitingTrainer = false
    }

    /// Asks again after an error: the error message goes, and the athlete's
    /// last message is sent again. False when the last message isn't an error.
    @discardableResult
    mutating func retry() -> Bool {
        guard !isAwaitingTrainer, messages.last?.isError == true else { return false }
        messages.removeLast()
        if messages.last?.author == .trainer { messages.removeLast() } // a partial reply
        isAwaitingTrainer = true
        return true
    }

    /// What goes to the server for a turn: every message except errors.
    var turnMessages: [ChatMessage] {
        messages.filter { !$0.isError && !$0.text.isEmpty }
    }

    // MARK: Time

    /// What the duration slider sends: "I have 1 hour 15 minutes."
    static func pickedDurationMessage(minutes: Int) -> String {
        "I have \(durationText(minutes: minutes))."
    }

    /// A time in words: "20 minutes", "1 hour", "1 hour 15 minutes", "2 hours".
    static func durationText(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        let hourText = hours == 1 ? "1 hour" : "\(hours) hours"
        let minuteText = rest == 1 ? "1 minute" : "\(rest) minutes"
        if hours == 0 { return minuteText }
        return rest == 0 ? hourText : "\(hourText) \(minuteText)"
    }

    // MARK: Days

    /// What a day picker sends: the days as people say them, then as the
    /// server reads them, e.g. "Plan these days: Mon 26 Oct, Wed 28 Oct
    /// (2026-10-26, 2026-10-28)".
    static func pickedDaysMessage(_ dates: [String]) -> String {
        let sorted = dates.sorted()
        return "Plan these days: \(sorted.map(dayLabel).joined(separator: ", ")) (\(sorted.joined(separator: ", ")))"
    }

    /// "Mon 26 Oct" in the athlete's locale; the date itself if it doesn't parse.
    static func dayLabel(_ date: String) -> String {
        guard let day = calendarDay(date) else { return date }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "Mon".
    static func weekdayLabel(_ date: String) -> String {
        calendarDay(date)?.formatted(.dateTime.weekday(.abbreviated)) ?? ""
    }

    /// "26".
    static func dayOfMonth(_ date: String) -> String {
        calendarDay(date)?.formatted(.dateTime.day()) ?? date
    }

    /// "YYYY-MM-DD" as midnight in the device's calendar.
    private static func calendarDay(_ date: String) -> Date? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// A note from the trainer that isn't a reply to a turn (the app
    /// explaining why an option can't run yet).
    mutating func appendTrainerNote(_ text: String) {
        guard !isAwaitingTrainer else { return }
        messages.append(ChatMessage(author: .trainer, text: text))
    }

    // MARK: Workout preview

    /// What a preview replaced by a revision says in the transcript from then
    /// on: it no longer starts with the preview prefix, so only the latest
    /// preview is "showing" to the coach, and its blocks aren't sent twice.
    static let supersededPreviewText = "(An earlier preview, since revised.)"

    /// The preview that can be accepted or changed now: the latest whole one.
    var currentPreview: ChatMessage? {
        messages.last { if case .ready = $0.preview?.state { return true } else { return false } }
    }

    /// Starts a preview as a new trainer message, streaming. Nil while the
    /// trainer is answering or another preview is under way.
    mutating func startPreview(revision: Int) -> UUID? {
        guard !isAwaitingTrainer, !isBusyWithPreview else { return nil }
        markLastAnswered()
        var message = ChatMessage(author: .trainer, text: "")
        message.preview = ChatPreview(state: .streaming, revision: revision)
        messages.append(message)
        isBusyWithPreview = true
        return message.id
    }

    /// The preview is whole: it becomes the one to accept or change, and the
    /// one it revised (if any) is superseded.
    mutating func finishPreview(_ id: UUID, draftId: String, revision: Int, message text: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        for other in messages.indices where other != index {
            if case .ready = messages[other].preview?.state {
                messages[other].preview?.state = .superseded
                messages[other].text = Self.supersededPreviewText
            }
        }
        messages[index].preview = ChatPreview(state: .ready(draftId: draftId), revision: revision)
        messages[index].text = text
        isBusyWithPreview = false
    }

    /// The preview failed: its message goes (the one before it, if any,
    /// stays current, since the server keeps it), and the coach says why.
    mutating func failPreview(_ id: UUID, message: String) {
        messages.removeAll { $0.id == id }
        isBusyWithPreview = false
        appendTrainerNote(message)
    }

    /// Accept was tapped: the current preview's draft id, or nil when there
    /// isn't one to accept.
    mutating func beginAccepting() -> String? {
        guard !isAwaitingTrainer, !isBusyWithPreview,
              let index = messages.lastIndex(where: { if case .ready = $0.preview?.state { return true } else { return false } }),
              let draftId = messages[index].preview?.draftId
        else { return nil }
        messages[index].preview?.state = .accepting(draftId: draftId)
        isBusyWithPreview = true
        return draftId
    }

    /// The save failed: the preview can be accepted again, and the coach says why.
    mutating func acceptFailed(_ message: String) {
        if let index = messages.lastIndex(where: { if case .accepting = $0.preview?.state { return true } else { return false } }),
           let draftId = messages[index].preview?.draftId {
            messages[index].preview?.state = .ready(draftId: draftId)
        }
        isBusyWithPreview = false
        appendTrainerNote(message)
    }

    private mutating func markLastAnswered() {
        guard let last = messages.indices.last, messages[last].author == .trainer else { return }
        messages[last].answered = true
    }
}
