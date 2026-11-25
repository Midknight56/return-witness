import XCTest

/// One real answer on the phone's own model, with no scripted answers. Run by hand on a cabled iPhone.
@MainActor
final class PhoneProofTests: XCTestCase {
  private func shot(_ app: XCUIApplication, _ name: String) {
    let a = XCTAttachment(screenshot: app.screenshot())
    a.name = name
    a.lifetime = .keepAlways
    add(a)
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
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1" { app.launchArguments.append("-fakeModel") }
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
    shot(app, "P01-answer")
    XCTAssertTrue(ok, "no On this device chip: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
  }

  func testTryItOnThisPhone() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-offline", "-seed", "-screen", "S20"]
    // PHONE_FAKE=1 (TEST_RUNNER_PHONE_FAKE on xcodebuild) checks the tap path on a simulator with scripted answers.
    if ProcessInfo.processInfo.environment["PHONE_FAKE"] == "1" { app.launchArguments.append("-fakeModel") }
    app.launch()
    if app.buttons["Skip"].waitForExistence(timeout: 4) { app.buttons["Skip"].tap() }
    tap(app, "gate.try")
    let ok = chip(app).waitForExistence(timeout: 120)
    shot(app, "P02-try-it")
    XCTAssertTrue(ok, "no On this device chip: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
  }
}
