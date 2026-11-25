import UIKit
import XCTest

/// On-device model proofs for a cabled iPhone or iPad.
@MainActor
final class PhoneProofTests: XCTestCase {
  private func shot(_ app: XCUIApplication, _ name: String) throws {
    let screen = XCUIScreen.main.screenshot()
    let image = try XCTUnwrap(screen.image.cgImage)
    let frame = app.windows.firstMatch.frame
    let scale = UIScreen.main.scale
    let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    let crop = frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral.intersection(bounds)
    let attachment: XCTAttachment
    if crop == bounds {
      attachment = XCTAttachment(screenshot: screen)
    } else {
      let window = try XCTUnwrap(image.cropping(to: crop), "App window is outside the screen capture: \(frame)")
      attachment = XCTAttachment(image: UIImage(cgImage: window))
    }
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func chip(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'On this device'")).firstMatch
  }

  private func type(_ app: XCUIApplication, _ id: String, _ text: String) {
    let f = app.textFields[id].exists ? app.textFields[id] : app.textViews[id]
    XCTAssertTrue(f.waitForExistence(timeout: 20), "no field \(id): \(app.staticTexts.allElementsBoundByIndex.prefix(10).map(\.label))")
    f.tap()
    f.typeText(text)
  }

  private func tap(_ app: XCUIApplication, _ id: String) {
    let b = app.buttons[id]
    XCTAssertTrue(b.waitForExistence(timeout: 20), "no button \(id): \(app.staticTexts.allElementsBoundByIndex.prefix(10).map(\.label))")
    b.tap()
  }

  func testOneAnswerOnThisPhone() throws {
    let useFake = ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1"
    #if targetEnvironment(simulator)
    guard useFake else {
      throw XCTSkip("The real on-device model needs a physical device. Use PHONE_FAKE=1 for scripted answers.")
    }
    #endif
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if useFake { app.launchArguments += ["-fakeModel", "-uiTest", "phoneProofNote"] }
    app.launch()
    if app.buttons["Skip"].waitForExistence(timeout: 4) { app.buttons["Skip"].tap() }
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    type(app, "setup.name", "Studio")
    tap(app, "setup.start")
    tap(app, "desk.new_rental")
    tap(app, "rental.open")
    tap(app, "capture.type")
    type(app, "capture.note", "Camera body: deep scratch on the front, next to the lens mount")
    tap(app, "up.feature_f2_note_marks")
    let ok = chip(app).waitForExistence(timeout: 120)
    try shot(app, "P01-answer")
    XCTAssertTrue(ok, "no On this device chip: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
  }

  func testTryItOnThisPhone() throws {
    let useFake = ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1"
    #if targetEnvironment(simulator)
    guard useFake else {
      throw XCTSkip("The real on-device model needs a physical device. Use PHONE_FAKE=1 for scripted answers.")
    }
    #endif
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline", "-seed", "-screen", "S20"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if useFake { app.launchArguments.append("-fakeModel") }
    app.launch()
    if app.buttons["Skip"].waitForExistence(timeout: 4) { app.buttons["Skip"].tap() }
    tap(app, "gate.try")
    let ok = chip(app).waitForExistence(timeout: 120)
    try shot(app, "P02-try-it")
    XCTAssertTrue(ok, "no On this device chip: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
  }
}
