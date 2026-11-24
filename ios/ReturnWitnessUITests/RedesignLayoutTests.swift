import XCTest

/// The 24 Nov 2026 redesign's frame on the rental screens: row 1 holds Home or Back with the status chips (once), the
/// large title is row 2, task screens drop the tab bar and pin their next step at the bottom, and the packet's copy
/// actions are list rows.
@MainActor
final class RedesignLayoutTests: XCTestCase {
  func testTaskScreensHaveTheHeaderLeadAndAPinnedNextStep() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline"]
    app.launch()
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Studio")
    app.buttons["setup.start"].tap()

    // The desk is a tab screen: the top bar holds the app name and the chips, and the tab bar shows.
    XCTAssertTrue(app.staticTexts["desk.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "bar.sync").count, 1)

    tapButton(app, "desk.kits")
    tapButton(app, "kits.new")
    tapButton(app, "kit.cancel")
    tapButton(app, "kits.back")
    tapButton(app, "desk.new_rental")
    tapButton(app, "rental.open")
    let title = app.staticTexts["capture.out_title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let window = app.windows.firstMatch.frame

    // Home sits in row 1, above the title, at the content edge.
    let home = app.buttons["home.title"]
    XCTAssertTrue(home.exists)
    XCTAssertLessThan(home.frame.maxY, title.frame.minY + 1, "Home is above the title")
    XCTAssertGreaterThanOrEqual(home.frame.minX, window.minX + 15)
    // The chips show once, beside Home, not in a second bar.
    XCTAssertFalse(app.staticTexts["bar.title"].exists, "no app name bar on a task screen")
    // No tab bar on a task screen.
    XCTAssertFalse(app.buttons["tab.home"].exists, "the tab bar hides on a task screen")
    // The next step is pinned in the bottom quarter, the filled sign button among it.
    let sign = app.buttons["sign.out"]
    let checkIn = app.buttons["capture.start_return"]
    XCTAssertTrue(sign.isHittable && checkIn.isHittable)
    XCTAssertGreaterThan(sign.frame.minY, window.height * 0.75)
    XCTAssertGreaterThan(checkIn.frame.minY, window.height * 0.75)

    // Back on the pair board is in row 1 too; Missing parts is pinned.
    tapButton(app, "capture.type")
    tapButton(app, "capture.confirm")
    tapButton(app, "capture.start_return")
    tapButton(app, "capture.type")
    tapButton(app, "capture.confirm")
    tapButton(app, "capture.pairs")
    let pairTitle = app.staticTexts["pair.title"]
    XCTAssertTrue(pairTitle.waitForExistence(timeout: 5))
    XCTAssertLessThan(app.buttons["common.back"].frame.maxY, pairTitle.frame.minY + 1)
    XCTAssertGreaterThan(app.buttons["pair.missing"].frame.minY, window.height * 0.75)
    XCTAssertFalse(app.buttons["tab.home"].exists)
  }

  private func tapButton(_ app: XCUIApplication, _ id: String) {
    let button = app.buttons[id]
    XCTAssertTrue(button.waitForExistence(timeout: 10), id)
    for _ in 0..<6 where !button.isHittable { app.swipeUp() }
    button.tap()
  }
}
