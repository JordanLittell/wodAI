//
//  FormatHeaderTests.swift
//  wodAITests
//
//  The prescription card's header: the server's formatHeader when it has one,
//  else the workout's format text. `format` itself stays as sent, since the
//  completion screen and analytics read it.

import Testing
@testable import wodAI

struct FormatHeaderTests {
    private func item(format: String?, formatHeader: String?) -> HIITWorkoutItem {
        var item = HIITWorkoutItem(
            id: 1, format: format, displayText: "", stimulus: "",
            constraintType: "time", constraintMagnitude: 960, timeCap: nil,
            timingScheme: nil, tags: []
        )
        item.formatHeader = formatHeader
        return item
    }

    @Test func showsTheServersHeader() {
        let workout = item(format: "Every 2 min x 8", formatHeader: "E2MOM 16")
        #expect(workout.header == "E2MOM 16")
        #expect(workout.format == "Every 2 min x 8")
    }

    @Test func fallsBackToTheFormatText() {
        #expect(item(format: "3 x AMRAP 5", formatHeader: nil).header == "3 x AMRAP 5")
        #expect(item(format: nil, formatHeader: nil).header == nil)
    }
}
