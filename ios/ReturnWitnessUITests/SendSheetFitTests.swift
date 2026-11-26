import XCTest

@MainActor
final class SendSheetFitTests: XCTestCase {
  func testActionsFitAtDefaultTextSize() {
    checkActions(screenshot: "what-goes-up-default", textSizeArguments: [])
  }

  func testActionsFitAtLargestTextSize() {
    checkActions(screenshot: "what-goes-up-accessibility-xxxl", textSizeArguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ])
  }

  private func checkActions(screenshot: String, textSizeArguments: [String]) {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-uiTest", "sendSheetFit"] + textSizeArguments
    app.launch()

    let send = app.buttons["up.send"]
    XCTAssertTrue(send.waitForExistence(timeout: 5), "The what-goes-up sheet opened")

    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = screenshot
    attachment.lifetime = .keepAlways
    add(attachment)

    let window = app.windows.firstMatch.frame
    // The iPhone SE has a Home button and a zero bottom safe-area inset.
    for (name, button) in [("Send", send), ("Not now", app.buttons["up.not_now"])] {
      let exists = button.exists
      let hittable = exists && button.isHittable
      let frame = exists ? button.frame : .null
      let fits = !frame.isEmpty && window.contains(frame)
      XCTContext.runActivity(named: "\(name): \(exists && hittable && fits ? "yes" : "no")") { _ in
        XCTAssertTrue(exists, "\(name) exists")
        XCTAssertTrue(hittable, "\(name) is hittable without scrolling")
        XCTAssertTrue(fits, "\(name) frame \(frame) fits inside \(window)")
      }
    }
  }
}
