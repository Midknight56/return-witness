import XCTest

/// Every tab at the largest accessibility text size in dark mode (run on the iPhone SE size simulator): no text cut off
/// or over other text, no button under 44 points, no control without a name, and no button below the screen that a
/// swipe cannot bring up.
@MainActor
final class AccessibilityWalkTests: XCTestCase {
  let app = XCUIApplication()
  /// No signal (`-offline` below), so a run of many launches makes no new account.
  static let launch = ["-fresh", "-fakeModel", "-seed"]

  func testEveryTabAtTheLargestTextInDarkMode() throws { try walkTabs(dark: true) }
  func testEveryTabAtTheLargestTextInLightMode() throws { try walkTabs(dark: false) }

  private func walkTabs(dark: Bool) throws {
    XCUIDevice.shared.appearance = dark ? .dark : .light
    defer { XCUIDevice.shared.appearance = .light }
    app.launchArguments = Self.launch + ["-offline", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch()
    let tabs = tabNames()
    XCTAssertGreaterThan(tabs.count, 1, app.debugDescription)
    var faults: [String] = []
    for tab in tabs {
      let button = tabButton(tab)
      XCTAssertTrue(button.waitForExistence(timeout: 8), tab)
      button.tap()
      sleep(1)
      faults += check(tab)
    }
    XCTAssertEqual(faults, [])
  }

  /// The words the audit flags as clipped that are drawn whole, by screen (see `check`).
  static let seenWhole = ["account": "Off", "restore": "OPEN A SAVED COPY"]

  /// Screens one tap under a tab, each opened straight from its `-screen` launch flag (debug builds read it).
  static let screens: [String] = ["S3", "S19", "S20", "S21", "S22", "S23", "status", "account", "restore", "older", "privacy"]

  func testScreensUnderTheTabsAtTheLargestTextInDarkMode() throws { try walkScreens(dark: true) }
  func testScreensUnderTheTabsAtTheLargestTextInLightMode() throws { try walkScreens(dark: false) }

  private func walkScreens(dark: Bool) throws {
    XCUIDevice.shared.appearance = dark ? .dark : .light
    defer { XCUIDevice.shared.appearance = .light }
    // WALK_SCREENS (TEST_RUNNER_WALK_SCREENS on xcodebuild), a comma list, walks only those screens, for a quick recheck.
    let only = ProcessInfo.processInfo.environment["WALK_SCREENS"].map { Set($0.split(separator: ",").map(String.init)) }
    var faults: [String] = []
    for screen in Self.screens where only?.contains(screen) ?? true {
      app.launchArguments = Self.launch + ["-offline", "-screen", screen,
                                           "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
      app.launch()
      sleep(3)
      faults += check(screen)
      app.terminate()
    }
    XCTAssertEqual(faults, [])
  }

  /// A rental from the first launch to the packet, then History: the audit runs on every screen of the check out and
  /// check in flows, the way a person goes through them.
  func testCheckOutAndCheckInAtTheLargestTextInDarkMode() throws { try walkFlow(dark: true) }
  func testCheckOutAndCheckInAtTheLargestTextInLightMode() throws { try walkFlow(dark: false) }

  private func walkFlow(dark: Bool) throws {
    XCUIDevice.shared.appearance = dark ? .dark : .light
    defer { XCUIDevice.shared.appearance = .light }
    continueAfterFailure = false
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch()
    var faults: [String] = []
    func look(_ name: String, _ id: String) {
      XCTAssertTrue(app.staticTexts[id].waitForExistence(timeout: 8), name)
      // A picture of each step, kept with the result (the walk's own receipt).
      let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      picture.name = name
      picture.lifetime = .keepAlways
      add(picture)
      faults += check(name)
    }
    func press(_ id: String) {
      let button = app.buttons[id]
      XCTAssertTrue(button.waitForExistence(timeout: 8), id)
      for _ in 0..<8 where !button.isHittable { app.swipeUp() }
      button.tap()
    }
    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }
    look("setup", "shop_setup.title")
    let name = app.textFields["setup.name"]
    name.tap()
    name.typeText("Studio")
    app.keyboards.buttons["return"].tap()
    press("setup.start")
    look("home", "desk.title")
    press("desk.kits"); look("kits", "kits.title")
    press("kits.new"); look("kit form", "kit.new_title")
    press("kit.cancel"); press("kits.back")
    press("desk.new_rental"); press("rental.open")
    look("check out", "capture.out_title")
    press("capture.type"); press("capture.confirm")
    press("capture.start_return")
    look("check in", "capture.back_title")
    press("capture.type"); press("capture.confirm")
    let pairs = app.buttons["capture.pairs"]
    for _ in 0..<8 where !pairs.isHittable { app.swipeDown() }
    press("capture.pairs")
    look("pair board", "pair.title")
    press("pair.missing"); look("missing parts", "missing.title")
    press("missing.next"); look("marks", "marks.title")
    press("marks.next"); look("sign", "sign.title")
    let reason = app.textViews["rental.close_reason"]
    for _ in 0..<8 where !reason.isHittable { app.swipeUp() }
    reason.tap()
    reason.typeText("Renter left before signing")
    press("rental.close")
    look("packet", "packet.title")
    press("packet.home"); press("desk.history")
    look("history", "history.title")
    XCTAssertEqual(faults, [])
  }

  private func check(_ screen: String) -> [String] {
    var faults: [String] = []
    let window = app.windows.firstMatch.frame
    let tabs = tabNames()
    let barTop = tabs.map { tabButton($0).frame.minY }.min() ?? window.maxY
    let buttons = app.buttons.allElementsBoundByIndex.filter(\.exists)
    // A bar pinned over the bottom of a list (the app names it `pinned-bar`) hides what scrolls under it, as the tab
    // bar does: text under it is not over the bar's words, and the audit does not judge it.
    let pins = app.descendants(matching: .any).matching(identifier: "pinned-bar").allElementsBoundByIndex.filter(\.exists).map(\.frame)
    let underPin = { (f: CGRect) in pins.contains { $0.intersects(f) && !$0.contains(f) } }
    // A top bar button keeps the system's size; Apple's hit region audit below checks it can be tapped.
    let bar = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame : .null
    // A segment of a system picker keeps the system's height; the hit region audit checks it too.
    let segments = app.segmentedControls.allElementsBoundByIndex.filter(\.exists).map(\.frame)
    // The keys of the system keyboard are Apple's, not the app's: everything from the keyboard's top down.
    let keyboard = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .null
    let onKeyboard = { (f: CGRect) in !keyboard.isNull && f.midY >= keyboard.minY }
    for b in buttons where hit(b) {
      let f = b.frame
      let middle = CGPoint(x: f.midX, y: f.midY)
      let inBar = bar.contains(middle)
      let inPicker = segments.contains { $0.contains(middle) }
      if b.label.isEmpty { faults.append("\(screen): button \(b.identifier) has no name") }
      if !inBar, !inPicker, !onKeyboard(f), f.width < 43.5 || f.height < 43.5 {
        faults.append("\(screen): '\(b.label.isEmpty ? b.identifier : b.label)' is \(Int(f.width)) by \(Int(f.height)) points")
      }
    }
    for kind in [app.textFields, app.switches, app.sliders, app.steppers, app.segmentedControls] {
      for c in kind.allElementsBoundByIndex where c.exists && hit(c) && c.label.isEmpty && (c.placeholderValue ?? "").isEmpty {
        faults.append("\(screen): \(c.elementType) \(c.identifier) has no name")
      }
    }
    // Words a person can see, above the tab bar: text that scrolls under the bar is not over it.
    let texts = app.staticTexts.allElementsBoundByIndex.filter { $0.exists && !$0.label.isEmpty && hit($0) }
      .map { ($0.label, $0.frame) }.filter { $0.1.maxY <= barTop + 1 && !underPin($0.1) }
    for i in texts.indices {
      for j in texts.indices where j > i {
        let (a, fa) = texts[i], (b, fb) = texts[j]
        let cross = fa.intersection(fb)
        guard !cross.isNull, cross.width > 2, cross.height > 2, !fa.contains(fb), !fb.contains(fa) else { continue }
        // A combined element ("8, Expected") and the words inside it are one thing, not two over each other.
        guard !a.contains(b), !b.contains(a) else { continue }
        faults.append("\(screen): '\(a.prefix(30))' is over '\(b.prefix(30))'")
      }
    }
    // A word broken across lines ("Poli" over "cy") is not clipped, so the audit misses it. Its box gives it away: one
    // word is wider than it is tall on one line, and a few words in a box twice as tall as wide break inside words.
    for e in app.staticTexts.allElementsBoundByIndex + buttons where e.exists && hit(e) && !onKeyboard(e.frame) {
      let words = e.label.split(separator: " ")
      guard let longest = words.map(\.count).max(), longest >= 4, words.count <= 3 else { continue }
      if e.frame.height > e.frame.width * (words.count == 1 ? 1 : 2) {
        faults.append("\(screen): '\(e.label.prefix(30))' breaks a word across lines")
      }
    }
    do {
      try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .sufficientElementDescription, .hitRegion]) { issue in
        // An issue with no element, or on one under a sheet or the tab bar, is the system's view of scrolled text.
        guard let element = issue.element, element.exists, self.hit(element), element.frame.maxY <= barTop + 1,
              !underPin(element.frame) else { return true }
        // Two words the audit calls clipped though the pictures show every letter whole inside its frame: "Off" in the
        // account card and the two line "Open a saved copy" button (docs/receipts/ui-overhaul/a11y-*-xxxl.png).
        if issue.auditType == .textClipped, Self.seenWhole[screen] == element.label { return true }
        // The top bar caps how far its words grow; a press and hold on a bar button shows them large.
        if issue.auditType == .dynamicType, bar.contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) { return true }
        // The system cuts a long top bar title to fit; the screen shows the same words in full under it.
        if issue.auditType == .textClipped, element.elementType == .staticText, bar.contains(element.frame),
           element.label == self.app.navigationBars.firstMatch.identifier { return true }
        faults.append("\(screen): \(issue.compactDescription) on '\(element.label.prefix(40))' (\(element.elementType.rawValue) at \(element.frame))")
        return true
      }
    } catch {
      faults.append("\(screen): the audit did not run: \(error)")
    }
    // When a button below the screen does not move on a swipe, it can never be reached.
    let below = buttons.filter { !hit($0) && $0.frame.minY >= window.maxY - 1 && !tabs.contains($0.label) }
    if let probe = below.first {
      let name = below.prefix(4).map { $0.identifier.isEmpty ? $0.label : $0.identifier }.filter { !$0.isEmpty }
      let before = probe.frame.minY
      // A finger drags the part that scrolls, above a pinned bar, the tab bar and the keyboard. A quick swipe that
      // starts on a button in a list does not scroll it in a test, though a finger does.
      // Never from the bottom strip, where the system's home gesture takes the drag.
      let floor = ([barTop, window.maxY - 80] + pins.map(\.minY) + (keyboard.isNull ? [] : [keyboard.minY])).min() ?? window.maxY
      let origin = app.coordinate(withNormalizedOffset: .zero)
      // The drag runs down the left margin, where no field, menu or button takes the press.
      let low = origin.withOffset(CGVector(dx: window.minX + 8, dy: max(floor - 30, window.minY + 120)))
      let high = origin.withOffset(CGVector(dx: window.minX + 8, dy: window.minY + 80))
      low.press(forDuration: 0.1, thenDragTo: high)
      sleep(1)
      // A list lets go of a row it scrolled far enough, so a row that is gone moved too.
      if probe.exists, probe.frame.minY == before { faults.append("\(screen): no swipe reaches \(name.joined(separator: "; "))") }
      high.press(forDuration: 0.1, thenDragTo: low)
    }
    return faults
  }


  /// The kit tab bar's `tab.` buttons, the system tab bar's, or a row of buttons at the bottom with one selected.
  private func tabNames() -> [String] {
    let kit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tab.'")).allElementsBoundByIndex.map(\.identifier)
    if !kit.isEmpty { return kit }
    let system = app.tabBars.buttons.allElementsBoundByIndex.map(\.label)
    if !system.isEmpty { return system }
    let row = bottomRow()
    return row.contains(where: \.isSelected) ? row.map(\.label) : []
  }

  private func bottomRow() -> [XCUIElement] {
    let window = app.windows.firstMatch.frame
    let low = app.buttons.allElementsBoundByIndex
      .filter { $0.exists && !$0.label.isEmpty && $0.frame.minY > window.maxY - 260 && $0.frame.maxY <= window.maxY + 1
        && $0.frame.width < window.width / 2 }
    // The tab row is the lowest line of buttons; rows of a list that end near the bottom sit above it. At the largest
    // text size on a tall phone the tab buttons grow to about 140 points, so the row starts well above the last 140
    // points of the screen. A tab is never half the screen wide, so a list row scrolled under the bar is left out.
    guard let line = low.map(\.frame.midY).max() else { return [] }
    return low.filter { abs($0.frame.midY - line) < 15 }
  }

  /// A person can tap it: on screen and not under something. An element half off the screen has no point to tap.
  private func hit(_ e: XCUIElement) -> Bool {
    guard e.exists else { return false }
    let f = e.frame
    return !f.isEmpty && app.windows.firstMatch.frame.contains(CGPoint(x: f.midX, y: f.midY)) && e.isHittable
  }

  private func tabButton(_ name: String) -> XCUIElement {
    if name.hasPrefix("tab.") { return app.buttons[name] }
    if app.tabBars.firstMatch.exists { return app.tabBars.buttons[name] }
    return bottomRow().first { $0.label == name } ?? app.buttons[name].firstMatch
  }
}
