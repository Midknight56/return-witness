import XCTest

/// With the keyboard up, each button between the top of the screen and the keyboard takes its own tap: it is the
/// element under its hit point, and the tap does not move the tab bar to another tab. Web phones lost 29 of 30 such
/// taps to the tab bar; this is the iPhone proof.
@MainActor
final class KeyboardTapTests: XCTestCase {
  func testEveryButtonAboveTheKeyboardTakesItsTapOnHistory() {
    let missed = missedTaps(field: "history.search") { app in
      let history = app.buttons["desk.history"]
      XCTAssertTrue(history.waitForExistence(timeout: 10))
      history.tap()
    }
    XCTAssertEqual(missed, [])
  }

  func testEveryButtonAboveTheKeyboardTakesItsTapOnTheNewKit() {
    let missed = missedTaps(field: "kit.name") { app in
      let kits = app.buttons["desk.kits"]
      XCTAssertTrue(kits.waitForExistence(timeout: 10))
      kits.tap()
      app.buttons["kits.new"].tap()
    }
    XCTAssertEqual(missed, [])
  }

  /// Opens the screen once to list its buttons, then opens it fresh for each button, focuses the field and taps it.
  private func missedTaps(field: String, open: (XCUIApplication) -> Void) -> [String] {
    continueAfterFailure = false
    let first = focused(field: field, open: open)
    let names = visibleButtons(first).map(\.name)
    XCTAssertFalse(names.isEmpty, "no button above the keyboard")
    var missed: [String] = []
    for (index, name) in names.enumerated() {
      let app = focused(field: field, open: open)
      let buttons = visibleButtons(app)
      guard index < buttons.count, buttons[index].name == name else {
        missed.append("\(name): not found the second time")
        continue
      }
      let button = buttons[index].element
      guard button.isHittable else {
        missed.append("\(name): covered")
        continue
      }
      button.tap()
      let more = app.buttons["tab.more"]
      if more.exists && more.isSelected { missed.append("\(name): went to the tab bar") }
    }
    return missed
  }

  private func focused(field: String, open: (XCUIApplication) -> Void) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-screen", "S3"]
    app.launch()
    open(app)
    let input = app.textFields[field]
    XCTAssertTrue(input.waitForExistence(timeout: 5))
    input.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keyboard did not open")
    // Read the buttons only when the keyboard has stopped moving, so a button at its edge counts the same each time.
    var top = app.keyboards.firstMatch.frame.minY
    for _ in 0..<20 {
      Thread.sleep(forTimeInterval: 0.25)
      let now = app.keyboards.firstMatch.frame.minY
      if now == top { break }
      top = now
    }
    // A task screen (the kit form) has no tab bar since the redesign; where the bar shows, Home is the chosen tab.
    let home = app.buttons["tab.home"]
    if home.exists { XCTAssertTrue(home.isSelected) }
    return app
  }

  /// The app's own buttons (the keyboard is in its own window) that lie whole between the screen top and the keyboard.
  /// A button that scrolled under the pinned bottom bar is out of view, so it is not counted; the bar's own button is.
  private func visibleButtons(_ app: XCUIApplication) -> [(name: String, element: XCUIElement)] {
    let window = app.windows.firstMatch.frame
    let keyboardTop = app.keyboards.firstMatch.frame.minY
    let buttons = app.windows.firstMatch.buttons.allElementsBoundByIndex
    let barTop = app.buttons["kit.save"].exists ? app.buttons["kit.save"].frame.minY : keyboardTop
    return buttons.compactMap { button in
      let frame = button.frame
      guard !button.identifier.hasPrefix("tab."), !frame.isEmpty,
            frame.minY >= window.minY, frame.maxY <= keyboardTop,
            button.identifier == "kit.save" || frame.maxY <= barTop else { return nil }
      return (button.identifier.isEmpty ? button.label : button.identifier, button)
    }
  }
}
