import XCTest

@MainActor
final class SkipPairTests: XCTestCase {
  func testSkippingAReturnViewShowsSkippedOnThePairBoard() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline"]
    app.launch()

    let tourSkip = app.buttons["Skip"]
    if tourSkip.waitForExistence(timeout: 5) { tourSkip.tap() }
    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("Studio")
    tap(app, "setup.start")
    tap(app, "desk.new_rental")
    tap(app, "rental.open")
    tap(app, "capture.start_return")
    tap(app, "capture.skip")

    let reason = app.textViews["capture.skip_reason"]
    XCTAssertTrue(reason.waitForExistence(timeout: 5))
    for _ in 0..<5 where !reason.isHittable { app.swipeUp() }
    reason.tap()
    reason.typeText("Case stayed closed")
    tap(app, "capture.confirm")

    let skipped = app.staticTexts["Skipped"]
    let title = app.staticTexts["pair.title"]
    // A kit with more views stays in capture after saving the first view.
    if !title.exists {
      let pairs = app.buttons["capture.pairs"]
      XCTAssertTrue(pairs.waitForExistence(timeout: 5))
      for _ in 0..<5 where !pairs.isHittable { app.swipeDown() }
      pairs.tap()
    }
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    _ = skipped.waitForExistence(timeout: 5)
    for _ in 0..<5 where skipped.exists && !skipped.isHittable { app.swipeUp() }
    // With PICS set (the picture runs), the pair board is saved before the checks, so before and after compare.
    if let dir = ProcessInfo.processInfo.environment["PICS"], !dir.isEmpty {
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appending(path: "pair-board.png"))
    }
    XCTAssertTrue(skipped.exists)
    XCTAssertTrue(skipped.isHittable)
    XCTAssertFalse(app.staticTexts["Missing 0"].exists)

    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = "Skipped return on pair board"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let button = app.buttons[id]
    XCTAssertTrue(button.waitForExistence(timeout: 5), id)
    for _ in 0..<6 where !button.isHittable { app.swipeUp() }
    button.tap()
  }
}
