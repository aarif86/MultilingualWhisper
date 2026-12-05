import XCTest

extension XCUIApplication {
    /// A tab by its label. The iPhone bottom tab bar is a `tabBars` element, but the
    /// iPad and foldable top tab bar is not, so match the button by name anywhere
    /// (`buttons` also contains the iPhone tab bar's buttons).
    func tabButton(_ name: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }
}
