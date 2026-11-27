import UIKit
import XCTest

@MainActor
final class IPadTopScreenTests: XCTestCase {
  private let app = XCUIApplication()

  func testHome() throws {
    try launch("S3")
    XCTAssertTrue(app.staticTexts["desk.title"].waitForExistence(timeout: 5))
    try check("Home", app.descendants(matching: .any)["bar.title"])
  }

  func testMore() throws {
    try launch("S19")
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    try check("More", app.descendants(matching: .any)["bar.title"])
  }

  func testDeviceModel() throws { try checkSheet("Device model", screen: "S20", button: "Back") }
  func testWhatGoesUp() throws { try checkSheet("What goes up", screen: "S21", button: "Close") }
  func testLedger() throws { try checkSheet("Ledger", screen: "S22", button: "Back") }
  func testAbout() throws { try checkSheet("About", screen: "S23", button: "Back") }
  func testStatus() throws { try checkSheet("Status", screen: "status", button: "Close") }
  func testAccount() throws { try checkSheet("Account", screen: "account", button: "Back") }
  func testOpenSavedCopy() throws { try checkSheet("Open a saved copy", screen: "restore", button: "Back") }
  func testOlderWorkspaces() throws { try checkSheet("Older workspaces", screen: "older", button: "Back") }
  func testPrivacy() throws { try checkSheet("Privacy", screen: "privacy", button: "Close") }

  func testSaveCopy() throws {
    try launch("S19")
    tapMoreControl(app.buttons["more.link.save"])
    try check("Back up workspace", app.buttons["Back"])
  }

  func testCloudHelp() throws {
    try launch("S19")
    tapMoreControl(app.buttons["Cloud help"])
    try check("Cloud help", app.buttons["Cancel"])
  }

  func testSyncMyData() throws {
    try launch("S19")
    tapMoreControl(app.buttons["Sync my data"])
    try check("Sync my data", app.buttons["Cancel"])
  }

  private func launch(_ screen: String) throws {
    #if targetEnvironment(simulator)
    // The simulator model identifies an iPad even when the app reports the phone idiom.
    let isPad = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]?.hasPrefix("iPad") == true
      || UIDevice.current.userInterfaceIdiom == .pad
    #else
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    #endif
    try XCTSkipUnless(isPad, "Window controls are tested on iPad.")
    continueAfterFailure = false

    app.launchArguments = ["-fresh", "-offline", "-seed", "-fakeModel", "-modelMissing", "-screen", screen,
                           "-AppleLanguages", "(en)"]
    app.launch()
  }

  private func checkSheet(_ name: String, screen: String, button: String) throws {
    try launch(screen)
    try check(name, app.buttons[button])
  }

  private func tapMoreControl(_ control: XCUIElement) {
    let scroll = app.scrollViews["more.scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: 5))
    for _ in 0..<5 where !control.isHittable { scroll.swipeUp() }
    XCTAssertTrue(control.isHittable, "Missing More control \(control).")
    control.tap()
  }

  private func check(_ screen: String, _ element: XCUIElement) throws {
    let window = app.windows.firstMatch
    XCTAssertTrue(window.waitForExistence(timeout: 5), screen)
    XCTAssertTrue(element.waitForExistence(timeout: 5), "\(screen) header \(element) is missing.")
    let windowFrame = window.frame
    let elementFrame = element.frame
    let controls = CGRect(x: windowFrame.minX, y: windowFrame.minY, width: 72, height: 84)
    try attachWindowScreenshot(screen, of: app, to: self)
    XCTAssertFalse(elementFrame.isEmpty, "\(screen) header has an empty frame.")
    XCTAssertTrue(windowFrame.contains(elementFrame), "\(screen) header frame \(elementFrame) is outside \(windowFrame).")
    XCTAssertFalse(elementFrame.intersects(controls), "\(screen) header frame \(elementFrame) overlaps window controls \(controls).")
  }
}
