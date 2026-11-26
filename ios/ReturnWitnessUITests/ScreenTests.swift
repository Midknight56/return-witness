import XCTest

@MainActor
final class ScreenTests: XCTestCase {
  func testMoreRendersTheCancelledGoogleLinkLine() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "cancelledLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_cancelled"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Google sign in did not finish. Try again.")
  }

  /// Every screen title is upper case on the board (CHECK OUT, PAIR BOARD); More is one too. VoiceOver keeps the word
  /// More, so the check reads the picture: in MORE the last letters reach the top of the M; in More they stop lower.
  func testTheMoreTitleIsUpperCaseLikeEveryScreenTitle() throws {
    let app = launch("-seed", "-screen", "S19")
    let title = app.staticTexts["more.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let shot = XCUIScreen.main.screenshot()
    let a = XCTAttachment(screenshot: shot); a.name = "more-title"; a.lifetime = .keepAlways; add(a)
    let image = try XCTUnwrap(shot.image.cgImage)
    let scale = CGFloat(image.width) / app.windows.firstMatch.frame.width
    let box = title.frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
    let ink = try XCTUnwrap(inkTops(image, in: box))
    let first = ink.prefix(ink.count / 4).min() ?? 0
    let last = ink.suffix(ink.count / 2).min() ?? 0
    XCTAssertLessThanOrEqual(CGFloat(last - first), 0.08 * box.height, "the last letters stop \(last - first) px below the M")
  }

  /// For each inked column of the box, the row of its highest ink pixel; columns with no ink are left out.
  private func inkTops(_ image: CGImage, in box: CGRect) -> [Int]? {
    let w = Int(box.width), h = Int(box.height)
    guard w > 0, h > 0, let crop = image.cropping(to: box) else { return nil }
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
    func value(_ x: Int, _ y: Int) -> Int { let i = (y * w + x) * 4; return Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2]) }
    let paper = value(w - 1, h - 1)
    return (0..<w).compactMap { x in (0..<h).first { y in abs(value(x, y) - paper) > 150 } }
  }

  func testTheGoogleLinkErrorLineRendersThePopupInstructions() {
    let app = launch("-seed", "-screen", "S19", "-uiTest", "blockedLink")
    app.buttons["more.link_google"].tap()

    let error = app.staticTexts["more.link_blocked"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertEqual(error.label, "Your browser closed the Google window. Allow popups for this site, then try again.")
  }

  func testASavedWorkspaceOpensHomeEvenWhenTheTourIsUnfinished() {
    let app = launch("-offline", "-uiTest", "savedWorkspace")

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.buttons["Skip"].exists)
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testFinishingTheTourWithAWorkspaceShowsHome() {
    let app = launch("-offline", "-uiTest", "finishTour")
    XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 5))
    app.buttons["test.finish-tour"].tap()

    assertHome(app, workspace: "Studio")
    XCTAssertFalse(app.staticTexts["Your workspace"].exists)
  }

  func testBothWorkspacesAndTheChoiceNotesFitInOrderOnA320PointScreen() {
    let app = launch("-offline", "-uiTest", "clashCard", "-AppleLocale", "en_US")
    let viewport = app.descendants(matching: .any)["test.clash.viewport"]
    XCTAssertTrue(viewport.waitForExistence(timeout: 5))
    let bounds = viewport.frame
    XCTAssertEqual(bounds.width, 320, accuracy: 1)
    XCTAssertEqual(bounds.height, 568, accuracy: 1)

    let expected = [
      "Account in use",
      "This device",
      "120 records, saved Nov 20, 2026",
      "Your account",
      "4321 records, saved Nov 18, 2026",
      "Use account workspace",
      "This device's workspace is saved in Older workspaces. Then the account workspace opens.",
      "Keep this workspace",
      "Nothing changes. This device keeps its own workspace.",
    ]
    // At accessibility text sizes the card is taller than the screen: it scrolls, and each row scrolls in whole.
    let largest = ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1"
    shot(largest ? "shell-clash-xxxl" : "shell-clash")
    var previous: XCUIElement?
    for label in expected {
      let element = viewport.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
      XCTAssertTrue(element.exists, label)
      if largest {
        for _ in 0..<12 where !bounds.insetBy(dx: -1, dy: -1).contains(element.frame) {
          let start = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
          start.press(forDuration: 0.05, thenDragTo: viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        }
      }
      let frame = element.frame
      XCTAssertFalse(frame.isEmpty, label)
      XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(frame), "\(label): \(frame) must fit in \(bounds)")
      // Both frames are read after any scroll, so the order holds at every text size.
      if let previous { XCTAssertGreaterThanOrEqual(frame.minY, previous.frame.maxY - 1, "\(label) follows the previous row") }
      previous = element
    }
  }

  /// At the largest text the send sheet's chips cut their words ("gemi..."): each chip wraps and keeps all of them.
  func testTheSendSheetChipsKeepTheirWordsAtTheLargestText() throws {
    let app = launch("-uiTest", "imageSend", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    let chip = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", ShellNames.longModel)).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: 5))
    let scroll = app.scrollViews.firstMatch
    let footer = app.otherElements["pinned-bar"]
    XCTAssertTrue(footer.exists)
    let bounds = scroll.frame
    let bottom = min(bounds.maxY, footer.frame.minY)
    let viewport = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bottom - bounds.minY)
    // Bring the entire chip above the pinned actions before taking the OCR sample.
    for _ in 0..<3 where chip.frame.maxY > viewport.maxY {
      let distance = min(chip.frame.maxY - viewport.maxY + 20, viewport.height * 0.75)
      let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        .withOffset(CGVector(dx: 0, dy: viewport.height - 8))
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                  withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    XCTAssertTrue(viewport.contains(chip.frame), "The full chip \(chip.frame) fits in the visible request area \(viewport)")
    shot("shell-send-chips-xxxl")
    // Each part of the name shows, in order: a cut chip ends early ("testmodelwit").
    let read = try readLines(chip, in: app).joined().lowercased()
    var rest = read[...]
    for part in ShellNames.longModel.split(separator: "-") {
      guard let found = rest.range(of: part) else { return XCTFail("\(part) is missing: the chip reads \(read)") }
      rest = rest[found.upperBound...]
    }
  }

  func testTheArchivedWorkspaceOpensFromOlderWorkspacesAfterSwitchingAccounts() {
    let app = launch("-screen", "S19", "-uiTest", "accountWorkspace")
    app.buttons["more.link_google"].tap()
    let useAccount = app.buttons.matching(NSPredicate(format: "label == %@", "Use account workspace")).firstMatch
    XCTAssertTrue(useAccount.waitForExistence(timeout: 5))
    useAccount.tap()
    XCTAssertTrue(useAccount.waitForNonExistence(timeout: 5))
    app.buttons["tab.home"].tap()
    assertHome(app, workspace: "Account studio")

    app.buttons["tab.more"].tap()
    app.buttons["Older workspaces"].tap()
    let title = app.staticTexts["Older workspaces"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "older.")).firstMatch
    XCTAssertTrue(row.exists)
    XCTAssertTrue(row.label.contains("This device's studio"))
    XCTAssertTrue(row.label.contains("1 record"), row.label)
    row.tap()
    app.buttons["restore.open"].tap()

    assertHome(app, workspace: "This device's studio")
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  /// With no model, Check again checks again and then says so under the button; before, the press showed nothing.
  func testCheckAgainWithNoModelSaysItIsStillMissing() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-modelMissing")
    let check = app.buttons["Check again"]
    XCTAssertTrue(check.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["gate.still_none"].exists)
    check.tap()
    XCTAssertTrue(app.staticTexts["gate.still_none"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["gate.still_none"].label, "Still no on device model here. Type your notes yourself, or turn on Cloud help in More.")
    shot("S20-check-again-no-model")
  }

  func testAnUnreportedAnswerShowsOnlyTheUnknownChip() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", "unknownSource")
    runModelProbe(app)

    XCTAssertTrue(app.staticTexts["Source not reported"].exists)
    XCTAssertFalse(app.staticTexts["On this device"].exists)
    XCTAssertFalse(app.staticTexts["In the cloud"].exists)
  }

  func testTryItShowsAPlainAnswer() {
    let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", "markedAnswer")
    runModelProbe(app, expected: "1. Circle")
  }

  func testAReportedSideStillShowsItsOwnChip() {
    for (scenario, words) in [("deviceSource", "On this device"), ("cloudSource", "In the cloud")] {
      let app = launch("-offline", "-seed", "-screen", "S20", "-uiTest", scenario)
      runModelProbe(app)
      XCTAssertTrue(app.staticTexts[words].exists, words)
      app.terminate()
    }
  }

  func testTheLocalPrivacyPageRendersItsTitleAndExplanation() {
    let app = launch("-offline", "-seed", "-screen", "privacy")
    XCTAssertTrue(app.staticTexts["Privacy"].waitForExistence(timeout: 5))
    let explanation = "Your workspace stays on this device unless you enable sync. You can review model sends in What goes up and remove your data from More."
    let body = app.staticTexts.matching(NSPredicate(format: "label == %@", explanation)).firstMatch
    XCTAssertTrue(body.exists)
  }

  func testTheStatusChipSaysOfflineWithNoSignal() {
    let app = launch("-offline", "-seed")
    XCTAssertTrue(app.staticTexts["Offline"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["0 bars"].exists)
    shot("shell-chip-offline")
  }

  /// A picture never goes up unseen: the send sheet shows it with its size, and Send waits for the image tick.
  func testAPictureSendShowsThePictureAndWaitsForTheTick() {
    let app = launch("-uiTest", "imageSend")
    let picture = app.images["up.image"]
    XCTAssertTrue(picture.waitForExistence(timeout: 5), "the picture is shown")
    XCTAssertTrue(app.staticTexts["120 x 80"].exists, "its size is shown")
    let send = app.buttons["up.send"]
    XCTAssertFalse(send.isEnabled, "Send waits for the tick")
    let tick = app.switches["up.image_tick"]
    XCTAssertTrue(tick.exists)
    XCTAssertEqual(tick.label, "I checked this image. It has no personal or confidential content.")
    tick.switches.firstMatch.tap()
    XCTAssertTrue(send.waitForExistence(timeout: 2) && send.isEnabled, "the tick lets Send go")
    shot("shell-send-picture")
  }

  func testHeaderChipsNeverCutTheirWordsWithALongName() {
    let app = launch("-offline", "-uiTest", "topBars")
    let idealSignal = app.descendants(matching: .any)["test.ideal.signal"]
    let idealSync = app.descendants(matching: .any)["test.ideal.sync"]
    XCTAssertTrue(idealSignal.waitForExistence(timeout: 5))
    for width in ["360", "375", "402", "longTitle"] {
      let bar = app.descendants(matching: .any)["test.bar.\(width)"]
      XCTAssertTrue(bar.exists, "\(width)")
      let title = bar.descendants(matching: .any)["bar.title"]
      let signal = bar.descendants(matching: .any)["bar.signal"]
      let sync = bar.descendants(matching: .any)["bar.sync"]
      XCTAssertTrue(title.exists && signal.exists && sync.exists, "\(width): title and both chips are shown")
      XCTAssertEqual(signal.frame.width, idealSignal.frame.width, accuracy: 1, "\(width): signal chip is cut")
      XCTAssertEqual(sync.frame.width, idealSync.frame.width, accuracy: 1, "\(width): sync chip is cut")
      for (a, b) in [(title, signal), (title, sync), (signal, sync)] {
        XCTAssertFalse(a.frame.intersects(b.frame), "\(width): \(a.identifier) overlaps \(b.identifier)")
      }
      for part in [title, signal, sync] {
        XCTAssertTrue(bar.frame.insetBy(dx: -1, dy: -1).contains(part.frame), "\(width): \(part.identifier) is outside the bar")
      }
      // Chips that cannot sit side by side move down whole: one above the other, never cut.
      if signal.frame.maxX + 1 > sync.frame.minX && signal.frame.minY < sync.frame.minY {
        XCTAssertGreaterThanOrEqual(sync.frame.minY, signal.frame.maxY - 1, "\(width): stacked chips overlap")
      }
    }
    // The title too long for a row ends in an ellipsis inside the bar; its full text stays its accessible label.
    let long = app.descendants(matching: .any)["test.bar.longTitle"].descendants(matching: .any)["bar.title"]
    XCTAssertEqual(long.label, "Hybrid Shell for the Night Shift Team")
    shot("shell-header-long-name")
  }

  func testTheSetupErrorIsPlainTextUnderTheField() {
    let app = launch("-offline")
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText(String(repeating: "a", count: 61))
    let error = app.staticTexts["Use 60 characters or fewer."]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["setup.start.why"].exists, "the error is not a button")
    XCTAssertGreaterThan(error.frame.minY, name.frame.maxY)
    XCTAssertLessThan(error.frame.maxY, app.buttons["setup.start"].frame.minY)
    XCTAssertFalse(app.buttons["setup.start"].isEnabled)
  }

  func testTheSetupNameStopsAtSixtyCharacters() {
    let app = launch("-offline")
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    let name = app.textFields["setup.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    XCTAssertEqual(name.placeholderValue, "Studio")
    name.tap()
    name.typeText(String(repeating: "a", count: 61))
    app.buttons["setup.start"].tap()
    XCTAssertTrue(app.staticTexts["Use 60 characters or fewer."].waitForExistence(timeout: 5))
    shot("shell-setup-name")
  }

  private func shot(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func launch(_ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel"] + flags
    // LARGEST_TEXT=1 (TEST_RUNNER_LARGEST_TEXT on xcodebuild) runs the walk at the largest accessibility text size.
    if ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1", !flags.contains("-UIPreferredContentSizeCategoryName") {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    app.launch()
    return app
  }

  private func assertHome(_ app: XCUIApplication, workspace: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(app.staticTexts[workspace].waitForExistence(timeout: 5), file: file, line: line)
    let home = app.buttons["tab.home"]
    XCTAssertEqual(home.label, "Home", file: file, line: line)
    XCTAssertTrue(home.isSelected, file: file, line: line)
  }

  private func runModelProbe(_ app: XCUIApplication, expected: String = "A short answer from the model.", file: StaticString = #filePath, line: UInt = #line) {
    let probe = app.buttons["gate.try"]
    XCTAssertTrue(probe.waitForExistence(timeout: 5), file: file, line: line)
    probe.tap()
    let answer = app.staticTexts["gate.result"]
    XCTAssertTrue(answer.waitForExistence(timeout: 5), file: file, line: line)
    if let d = ProcessInfo.processInfo.environment["PICS"], !d.isEmpty { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d).appending(path: "answer.png")) }
    XCTAssertEqual(answer.label, expected, file: file, line: line)
  }
}

/// Names the shell test scenarios show, shared with the app's ShellTestScenario.
enum ShellNames {
  static let longModel = "test-model-with-a-long-name"
}
