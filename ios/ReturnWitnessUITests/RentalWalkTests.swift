import XCTest

@MainActor
final class RentalWalkTests: XCTestCase {
  func testShopCheckoutReturnAndPacket() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline"]
    // LARGEST_TEXT=1 (TEST_RUNNER_LARGEST_TEXT on xcodebuild) runs the walk at the largest accessibility text size.
    let env = ProcessInfo.processInfo.environment
    if env["LARGEST_TEXT"] == "1" {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    // TEXT_SIZE (a content size category name) and WIDTH (points) take the board's 320 point, 200% text pictures.
    if let size = env["TEXT_SIZE"] { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
    if let width = env["WIDTH"] { app.launchArguments += ["-width", width] }
    app.launch()

    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    shot(app, "S02 Setup", "shop_setup.title")
    let name = app.textFields["setup.name"]
    name.tap()
    name.typeText("Studio")
    tap(app, "setup.start")
    shot(app, "S03 Home", "desk.title")
    tap(app, "desk.kits")
    shot(app, "S04 Kits", "kits.title")
    tap(app, "kits.new")
    shot(app, "S05 Kit", "kit.new_title")
    tap(app, "kit.cancel")
    tap(app, "kits.back")
    tap(app, "desk.new_rental")
    tap(app, "rental.open")
    shot(app, "S06 Out", "capture.out_title")
    tap(app, "capture.type")
    tap(app, "capture.confirm")
    tap(app, "capture.start_return")
    shot(app, "S07 Back", "capture.back_title")
    tap(app, "capture.type")
    tap(app, "capture.confirm")
    let pairs = app.buttons["capture.pairs"]
    for _ in 0..<5 where !pairs.isHittable { app.swipeDown() }
    tap(app, "capture.pairs")
    shot(app, "S08 Pair", "pair.title")
    tap(app, "pair.missing")
    shot(app, "S09 Missing", "missing.title")
    tap(app, "missing.next")
    shot(app, "S10 Marks", "marks.title")
    tap(app, "marks.next")
    shot(app, "S11 Sign", "sign.title")
    let reason = app.textViews["rental.close_reason"]
    for _ in 0..<6 where !reason.isHittable { app.swipeUp() }
    reason.tap()
    reason.typeText("Renter left before signing")
    tap(app, "rental.close")
    shot(app, "S12 Packet", "packet.title")
    tap(app, "packet.home")
    tap(app, "desk.history")
    shot(app, "S13 History", "history.title")
  }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let button = app.buttons[id]
    XCTAssertTrue(button.waitForExistence(timeout: 5), id)
    for _ in 0..<6 where !button.isHittable { app.swipeUp() }
    button.tap()
  }

  private func shot(_ app: XCUIApplication, _ name: String, _ id: String) {
    XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 5), name)
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
