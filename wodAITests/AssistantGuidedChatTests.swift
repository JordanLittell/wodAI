//
//  AssistantGuidedChatTests.swift
//  wodAITests
//
//  Write Workout for Today's guided answers: the duration slider, "Something
//  else" on generated options, and the whiteboard camera beside the message
//  field.
//

import Foundation
import Testing
@testable import wodAI

struct DurationTextTests {
    @Test func timesReadAsPeopleSayThem() {
        #expect(ChatTranscript.durationText(minutes: 20) == "20 minutes")
        #expect(ChatTranscript.durationText(minutes: 45) == "45 minutes")
        #expect(ChatTranscript.durationText(minutes: 60) == "1 hour")
        #expect(ChatTranscript.durationText(minutes: 75) == "1 hour 15 minutes")
        #expect(ChatTranscript.durationText(minutes: 90) == "1 hour 30 minutes")
        #expect(ChatTranscript.durationText(minutes: 120) == "2 hours")
        #expect(ChatTranscript.durationText(minutes: 121) == "2 hours 1 minute")
    }

    @Test func thePickedTimeGoesBackAsASentence() {
        #expect(ChatTranscript.pickedDurationMessage(minutes: 75) == "I have 1 hour 15 minutes.")
    }

    @Test func theSlidersEndsAreShort() {
        #expect(DurationPicker.endLabel(20) == "20 min")
        #expect(DurationPicker.endLabel(120) == "2 hr")
    }
}

struct DurationPickerDecodingTests {
    private let payload = #"{"minMinutes":20,"maxMinutes":120,"stepMinutes":5,"defaultMinutes":60}"#

    @Test func aPickDurationSuggestionCarriesItsRange() {
        let action = ChatSuggestion.Action(serverValue: "PICK_DURATION", payload: payload)
        let range = ChatDurationRange(minMinutes: 20, maxMinutes: 120, stepMinutes: 5, defaultMinutes: 60)
        #expect(action == .pickDuration(range))
        let suggestion = ChatSuggestion(id: "pick-duration", label: "Pick time", action: action)
        #expect(!suggestion.isOption)
        let message = ChatMessage(author: .trainer, text: "How much time do you have?", suggestions: [suggestion])
        #expect(message.answers == [.pickDuration(suggestion, range: range)])
    }

    @Test func aRangeThatCantBeDrawnIsHidden() {
        for payload in [nil, "", "not json", #"{"minMinutes":20}"#,
                        #"{"minMinutes":120,"maxMinutes":20,"stepMinutes":5,"defaultMinutes":60}"#,
                        #"{"minMinutes":20,"maxMinutes":120,"stepMinutes":0,"defaultMinutes":60}"#,
                        #"{"minMinutes":20,"maxMinutes":120,"stepMinutes":5,"defaultMinutes":150}"#] as [String?] {
            let suggestion = ChatSuggestion(id: "d", label: "Pick time", action: .init(serverValue: "PICK_DURATION", payload: payload))
            #expect(!suggestion.isSupported)
        }
    }

    @Test func theSliderSnapsToItsSteps() {
        let range = ChatDurationRange(minMinutes: 20, maxMinutes: 120, stepMinutes: 5, defaultMinutes: 60)
        #expect(range.snapped(73) == 75)
        #expect(range.snapped(5) == 20)
        #expect(range.snapped(500) == 120)
    }

    @MainActor @Test func pickingATimeSendsItAsTheAthletesReply() async {
        let range = ChatDurationRange(minMinutes: 20, maxMinutes: 120, stepMinutes: 5, defaultMinutes: 60)
        let picker = ChatSuggestion(id: "pick-duration", label: "Pick time", action: .pickDuration(range))
        var requests: [AssistantTurnRequest] = []
        var events: [AnalyticsEvent] = []
        let viewModel = AssistantChatViewModel(
            loadGreeting: { ChatGreeting(text: "How much time do you have?", suggestions: [picker]) },
            runTurn: { request in
                requests.append(request)
                return AsyncThrowingStream { $0.finish() }
            },
            defaults: UserDefaults(suiteName: "AssistantGuidedChatTests-\(UUID().uuidString)")!,
            track: { events.append($0) }
        )
        await viewModel.load()

        viewModel.answer("pick_duration", ChatTranscript.pickedDurationMessage(minutes: 75))
        #expect(requests.count == 1)
        #expect(requests[0].messages.last?.text == "I have 1 hour 15 minutes.")
        #expect(events.contains(.assistantOptionTapped(option: "pick_duration", flow: nil)))
    }
}

struct SomethingElseTests {
    private let options = [
        ChatSuggestion(id: "reply-1", label: "Strength", action: .reply),
        ChatSuggestion(id: "reply-2", label: "Cardio", action: .reply),
    ]

    @Test func generatedRepliesEndWithSomethingElse() {
        var chat = ChatTranscript.bundled(firstName: nil)
        let sent = chat.send("Write me a workout")
        #expect(sent)
        chat.setTrainerSuggestions(options, allowCustomAnswer: true)
        chat.finishTrainerReply(text: "What do you want to focus on?")
        #expect(chat.messages.last?.answers == [.options(options, allowCustomAnswer: true)])
    }

    @Test func listsTheServerDoesntMarkHaveNoSomethingElse() {
        var chat = ChatTranscript.bundled(firstName: nil)
        let sent = chat.send("hi")
        #expect(sent)
        chat.setTrainerSuggestions(options)
        #expect(chat.messages.last?.answers == [.options(options, allowCustomAnswer: false)])
    }

    @MainActor @Test func aTypedAnswerGoesBackAsTheAthletesReplyOnce() async {
        var requests: [AssistantTurnRequest] = []
        let viewModel = AssistantChatViewModel(
            loadGreeting: { ChatGreeting(text: "Focus?", suggestions: [ChatSuggestion(id: "reply-1", label: "Strength", action: .reply)]) },
            runTurn: { request in
                requests.append(request)
                return AsyncThrowingStream { $0.finish() }
            },
            defaults: UserDefaults(suiteName: "SomethingElseTests-\(UUID().uuidString)")!
        )
        await viewModel.load()

        viewModel.answer("something_else", "Gymnastics skills")
        #expect(requests.count == 1)
        #expect(requests[0].messages.last?.text == "Gymnastics skills")
        #expect(viewModel.transcript.messages[0].answered)
    }
}

struct WhiteboardCameraTests {
    @Test func theCameraSaysWhatItDoes() {
        var tapped = false
        let camera = ChatBarAccessory.whiteboardCamera { tapped = true }
        #expect(camera.systemImage == "camera.viewfinder")
        #expect(camera.accessibilityLabel.contains("whiteboard"))
        #expect(camera.hint?.contains("whiteboard") == true)
        camera.action()
        #expect(tapped)
    }

    @Test func itsHintShowsUntilSeen() {
        let hints = ChatBarHints(defaults: UserDefaults(suiteName: "WhiteboardCameraTests-\(UUID().uuidString)")!)
        let camera = ChatBarAccessory.whiteboardCamera {}
        #expect(hints.shows(camera))
        hints.markSeen(camera)
        #expect(!hints.shows(camera))
        #expect(!hints.shows(ChatBarAccessory(id: "plain", systemImage: "mic", accessibilityLabel: "Talk", action: {})))
    }

    @MainActor @Test func tappingItIsTracked() {
        var events: [AnalyticsEvent] = []
        let viewModel = AssistantChatViewModel(
            loadGreeting: { ChatGreeting(text: "Hi", suggestions: []) },
            runTurn: { _ in AsyncThrowingStream { $0.finish() } },
            defaults: UserDefaults(suiteName: "WhiteboardCameraTests-\(UUID().uuidString)")!,
            track: { events.append($0) }
        )
        viewModel.recordAccessoryTapped("whiteboard")
        #expect(events == [.assistantOptionTapped(option: "whiteboard", flow: nil)])
    }
}
