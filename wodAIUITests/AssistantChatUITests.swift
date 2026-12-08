//
//  AssistantChatUITests.swift
//  wodAIUITests
//
//  The assistant button on the Workout page opens the trainer chat and the
//  chat closes back to the same day, on fixtures (`-uiTesting`).
//

import XCTest

final class AssistantChatUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-uiTestingDestination", "training"]
        app.launch()
    }

    @MainActor
    func testOpeningAndClosingTheChat() throws {
        let button = app.buttons["assistantButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        // The + menu is gone.
        XCTAssertFalse(app.buttons["Add"].exists)
        let navigationBar = app.navigationBars.firstMatch
        XCTAssertTrue(navigationBar.exists)
        attachScreenshot("A5-workout-page")

        button.tap()
        // The bundled greeting shows at once, whatever the network does.
        // The button is labeled "Coach" too, so the chat is found by its ✕.
        let close = app.buttons["Close assistant"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Write Workout for Today"].waitForExistence(timeout: 5))
        // The whiteboard is a camera button beside the message field, not an option.
        XCTAssertTrue(app.buttons["Scan a whiteboard to import a workout"].exists)
        XCTAssertFalse(app.buttons["Import Workout From Whiteboard"].exists)
        XCTAssertFalse(button.exists)
        // Full screen: the page's navigation bar (menu, week title) is hidden.
        XCTAssertTrue(waitForDisappearance(of: navigationBar))
        attachScreenshot("A5-chat-open")

        close.tap()
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertFalse(close.exists)
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
    }

    /// Write Workout for Today ends in a lettered preview in the chat;
    /// Accept closes the chat and the session is on the Workout page.
    @MainActor
    func testAPreviewIsAcceptedOntoTheWorkoutPage() throws {
        app.buttons["assistantButton"].tap()
        let writeToday = app.buttons["Write Workout for Today"]
        XCTAssertTrue(writeToday.waitForExistence(timeout: 5))
        writeToday.tap()

        let accept = app.buttons["preview-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["UI Preview"].exists)
        XCTAssertTrue(app.staticTexts["Back Squat"].exists)
        XCTAssertTrue(app.buttons["preview-change"].exists)
        attachScreenshot("preview-in-chat")

        accept.tap()
        XCTAssertTrue(app.buttons["assistantButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["UI Preview"].waitForExistence(timeout: 5))
        attachScreenshot("preview-accepted")
    }

    private func waitForDisappearance(of element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: 5) == .completed
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
