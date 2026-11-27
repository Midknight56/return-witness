import XCTest

@MainActor
final class JudgePathTests: XCTestCase {
  func testLedgerShowsCloudFailuresInPlainWordsWithRetryTime() {
    let app = launch("judgeLedger")
    let retries = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Waiting for the cloud. Next try "))
    XCTAssertTrue(retries.firstMatch.waitForExistence(timeout: 5))
    XCTAssertEqual(retries.count, 2)
    XCTAssertTrue(app.staticTexts["Last error: The cloud is busy"].exists)
    XCTAssertTrue(app.staticTexts["Last error: The cloud limit was reached"].exists)
  }

  func testCloudApprovalLeadsWithPartLabelsAndKeepsExactTextAvailable() {
    let app = launch("judgeComparison")
    openComparison(app)
    XCTAssertTrue(app.staticTexts["Camera body"].exists)
    XCTAssertTrue(app.staticTexts["Grip was clean"].exists)
    XCTAssertTrue(app.staticTexts["Small scratch by the grip"].exists)
    let exactText = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "part_id")).firstMatch
    XCTAssertFalse(exactText.exists)
    let show = app.buttons["Show exact request"]
    for _ in 0..<5 where !show.isHittable { app.swipeUp() }
    XCTAssertTrue(show.isHittable)
    if show.isHittable { show.tap() }
    XCTAssertTrue(exactText.exists)
  }

  func testKitComparisonShowsHowManyMarksItAdded() {
    let app = launch("judgeComparison")
    openComparison(app)
    app.buttons["up.send"].tap()
    XCTAssertTrue(app.staticTexts["Kit comparison finished. 1 mark added to Review marks."].waitForExistence(timeout: 10))
  }

  private func launch(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-uiTest", scenario]
    app.launch()
    return app
  }

  private func openComparison(_ app: XCUIApplication) {
    let compare = app.buttons["Compare kit"]
    XCTAssertTrue(compare.waitForExistence(timeout: 5))
    if !compare.isHittable { app.swipeUp() }
    compare.tap()
    XCTAssertTrue(app.buttons["up.send"].waitForExistence(timeout: 5))
  }
}
