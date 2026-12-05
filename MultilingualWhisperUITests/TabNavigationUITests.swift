import XCTest

final class TabNavigationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwitchingToDictionaryTabShowsDictionaryScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabBars.buttons["Dictionary"].tap()
        XCTAssertTrue(app.navigationBars["Custom Dictionary"].waitForExistence(timeout: 5))
    }

    func testSwitchingToSettingsTabShowsSettingsScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        // The Form is lazy: the Keyboard section sits below the fold on a small
        // screen, so scroll until the row has been created.
        let keyboardRow = app.buttons["Set up the Nasar Flow keyboard"]
        var swipes = 0
        while !keyboardRow.exists && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(keyboardRow.exists)
    }

    func testCanNavigateBackToHomeTabFromSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["Start recording"].waitForExistence(timeout: 5))
    }
}
