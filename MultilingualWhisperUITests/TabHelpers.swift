import XCTest

extension XCUIApplication {
    /// A tab by its label. The iPhone bottom tab bar is a `tabBars` element, but the
    /// iPad and foldable top tab bar is not, so match the button by name anywhere
    /// (`buttons` also contains the iPhone tab bar's buttons).
    func tabButton(_ name: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }
}

extension XCUIElement {
    /// Home is a lazy List: at accessibility text sizes on a small phone the mic row
    /// sits below the fold and does not exist until scrolled to. Swipe up until it does.
    @discardableResult
    func existsAfterScrolling(in app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        if waitForExistence(timeout: timeout) { return true }
        var swipes = 0
        while !exists && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        return exists
    }
}
