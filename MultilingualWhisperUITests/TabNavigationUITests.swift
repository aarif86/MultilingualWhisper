import XCTest

final class TabNavigationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwitchingToDictionaryTabShowsDictionaryScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabButton("Dictionary").tap()
        XCTAssertTrue(app.navigationBars["Dictionary"].waitForExistence(timeout: 5))
    }

    func testSwitchingToSettingsTabShowsSettingsScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabButton("Settings").tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        // The Form is lazy: the Keyboard section sits below the fold on a small
        // screen, so scroll until the row has been created.
        let keyboardRow = app.buttons["Set up the Nasar Flow keyboard"]
        var swipes = 0
        while !keyboardRow.exists && swipes < 12 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(keyboardRow.exists)
    }

    func testCanNavigateBackToHomeTabFromSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        app.tabButton("Settings").tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        app.tabButton("Home").tap()
        XCTAssertTrue(app.buttons["Start recording"].existsAfterScrolling(in: app))
    }
}
