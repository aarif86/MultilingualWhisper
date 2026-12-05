import XCTest

/// The three first-run screens: shown on a fresh install, walked with Continue,
/// dismissed onto Home, and not shown again on the next launch. The microphone
/// button is deliberately never tapped - that raises a system prompt the
/// Simulator cannot answer non-interactively.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFirstLaunchWalksFourScreensThenLandsOnHome() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-onboarding"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Say it how you say it."].waitForExistence(timeout: 10))
        let next = app.buttons["onboarding.continue"]
        XCTAssertTrue(next.exists)

        next.tap()
        XCTAssertTrue(app.staticTexts["Choose your languages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["onboarding.download.singlish"].exists)

        next.tap()
        XCTAssertTrue(app.staticTexts["Add the keyboard"].waitForExistence(timeout: 5))
        // "Open Settings" would leave the app, so use the secondary button.
        app.buttons["onboarding.done"].tap()
        XCTAssertTrue(app.staticTexts["Why Full Access?"].waitForExistence(timeout: 5))
        XCTAssertEqual(next.label, "Start dictating")

        next.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Say it how you say it."].exists)
    }

    func testSkipGoesStraightToHomeAndStaysDismissedOnRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-onboarding"]
        app.launch()

        XCTAssertTrue(app.buttons["onboarding.skip"].waitForExistence(timeout: 10))
        app.buttons["onboarding.skip"].tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Say it how you say it."].exists)
    }
}
