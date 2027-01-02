//
//  MetconFeedUITests.swift
//  wodAIUITests
//
//  The first release's shell: the Workout page is the metcon feed (fixtures
//  under -uiTesting, "UI Metcon 1"…), the menu holds only Workout, Saved,
//  Equipment and Skills under the profile, which opens from the menu's top.
//

import XCTest

final class MetconFeedUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
    }

    func testStartNowSkipsTheGetReadyCountdown() {
        let start = app.buttons["Start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.staticTexts["GET READY"].waitForExistence(timeout: 3))

        app.buttons["Start now"].tap()
        // The clock runs at once rather than after the 10 s countdown.
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["GET READY"].exists)
    }

    func testTheFeedCyclesMetcons() {
        let first = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'UI Metcon'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let firstTitle = first.label
        XCTAssertFalse(app.buttons["feedPreviousButton"].isEnabled)

        app.buttons["feedNextButton"].tap()
        let next = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'UI Metcon' AND label != %@", firstTitle)).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Start"].exists)

        // Previous comes back to the first card, where it's disabled.
        let previous = app.buttons["feedPreviousButton"]
        XCTAssertTrue(previous.isEnabled)
        previous.tap()
        XCTAssertTrue(app.staticTexts[firstTitle].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["feedPreviousButton"].isEnabled)
    }

    func testMovementFiltersAddAndRemove() {
        XCTAssertFalse(app.buttons["filter-body"].exists)
        app.buttons["addMovementFilter"].tap()
        let thrusters = app.buttons["movementOption-Thrusters"]
        XCTAssertTrue(thrusters.waitForExistence(timeout: 5))
        thrusters.tap()
        XCTAssertTrue(app.buttons["movementChip-Thrusters"].waitForExistence(timeout: 5))

        // Add still offered; a second pick narrows further.
        app.buttons["addMovementFilter"].tap()
        let burpees = app.buttons["movementOption-Burpees"]
        XCTAssertTrue(burpees.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["movementOption-Thrusters"].exists)
        burpees.tap()
        XCTAssertTrue(app.buttons["movementChip-Burpees"].waitForExistence(timeout: 5))

        // Chips wrap rather than running off the screen.
        let screen = app.windows.firstMatch.frame
        for id in ["movementChip-Thrusters", "movementChip-Burpees", "addMovementFilter"] {
            XCTAssertLessThanOrEqual(app.buttons[id].frame.maxX, screen.maxX, id)
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "filter-bar-wrapped"
        shot.lifetime = .keepAlways
        add(shot)

        // Remove one.
        app.buttons["movementChip-Thrusters"].tap()
        XCTAssertFalse(app.buttons["movementChip-Thrusters"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["movementChip-Burpees"].exists)
    }

    func testAMissingPieceLeavesTheFeedAndUndoBringsItBack() {
        let titles = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'UI Metcon'"))
        XCTAssertTrue(titles.firstMatch.waitForExistence(timeout: 5))
        let title = titles.firstMatch.label

        // Every fixture needs kettlebells, so without them nothing is left.
        app.buttons["equipment-Kettlebells"].tap()
        let missing = app.buttons["I don't have this"]
        XCTAssertTrue(missing.waitForExistence(timeout: 3))
        attach("equipment-row")
        missing.tap()
        XCTAssertTrue(app.staticTexts["No metcons fit your gym"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open Equipment"].exists)
        attach("equipment-removed")

        app.buttons["undoRemoveEquipment"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["equipment-Kettlebells"].exists)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func openMenu() {
        let menu = app.buttons["menuButton"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        XCTAssertTrue(app.buttons["closeMenuButton"].waitForExistence(timeout: 3))
    }

    private func openProfile() {
        openMenu()
        app.buttons["profileButton"].tap()
    }

    func testTheMenuShowsTheProfileAndFillsThePage() {
        openMenu()
        let profile = app.buttons["profileButton"]
        XCTAssertTrue(profile.label.contains("Ada Lovelace"), profile.label)
        XCTAssertTrue(profile.label.contains("ada@example.com"), profile.label)
        XCTAssertFalse(app.buttons["menuButton"].isHittable) // covered
        app.buttons["closeMenuButton"].tap()
        XCTAssertTrue(app.buttons["menuButton"].waitForExistence(timeout: 3))
    }

    func testANewNameShowsInTheMenu() {
        openProfile()
        let last = app.textFields["Last name"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        last.tap()
        last.typeText("x")
        app.buttons["Save"].tap()
        app.buttons["Close"].tap()
        let renamed = app.buttons.matching(NSPredicate(format: "identifier == 'profileButton' AND label CONTAINS 'x'")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
    }

    func testTheMenuShowsOnlyThisReleasesPages() {
        openMenu()
        attach("menu")
        for label in ["Workout", "Saved", "Equipment", "Skills", "Sign Out"] {
            XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 3), label)
        }
        for label in ["Training", "Activity", "Devices", "Connect"] {
            XCTAssertFalse(app.buttons[label].exists, label)
        }
    }

    func testProfileOpensFromTheTopOfTheMenu() {
        openProfile()
        XCTAssertTrue(app.textFields["usernameField"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["deleteAccountButton"].exists)
    }

    func testTheProfileSwitchesLoadsBetweenLbAndKg() {
        // Every fixture card has a 24 kg swing (the feed is shuffled, so
        // which card comes first varies).
        XCTAssertTrue(app.staticTexts["52 lb"].waitForExistence(timeout: 5)) // 52.9, rounded down

        openProfile()
        let picker = app.segmentedControls["weightUnitPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["lb"].isSelected)
        picker.buttons["kg"].tap()
        XCTAssertTrue(picker.buttons["kg"].isSelected)
        app.buttons["Close"].tap()
        app.buttons["closeMenuButton"].tap()

        XCTAssertTrue(app.staticTexts["24 kg"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["52 lb"].exists)

        // Back to lb, so the next run starts where it expects.
        openProfile()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.buttons["lb"].tap()
    }
}
