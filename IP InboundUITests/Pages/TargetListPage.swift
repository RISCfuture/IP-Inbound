import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

struct TargetListPage: Page {
  /// The share of the window's width below which the target list is a sidebar beside a detail pane.
  private static let sidebarWidthFraction = 0.75

  let app: XCUIApplication

  var isDisplayed: Bool {
    get async {
      await app.buttons["addTargetButton"].wait(timeout: 15)
    }
  }

  var listView: XCUIElement { app.descendant(id: "targetList") }
  var addTargetButton: XCUIElement { app.buttons["addTargetButton"] }
  var tutorialButton: XCUIElement { app.buttons["tutorialButton"] }

  var targetCount: Int {
    app.cells.count
  }

  /**
   Whether the target list sits in a sidebar beside a detail pane rather than filling the window.

   Read from the layout rather than the device idiom: iPhone Duo's inner display lays the app out
   in two panes while still reporting itself a phone. Only meaningful while the list is on screen.
   */
  var isBesideDetail: Bool {
    let list = listView.frame.width
    let window = app.windows.firstMatch.frame.width
    return list < window * Self.sidebarWidthFraction
  }

  // MARK: - Methods

  @discardableResult
  func tapAddTarget() async throws -> TargetSetupPage {
    try #require(await addTargetButton.wait(timeout: 15), "addTargetButton should appear")
    addTargetButton.forceTap()
    return TargetSetupPage(app: app)
  }

  @discardableResult
  func createTarget(named name: String) async throws -> TargetSetupPage {
    let setupPage = try await tapAddTarget()
    try #require(await setupPage.isDisplayed, "Target setup page should appear")
    try await setupPage.enterTargetName(name)
    return setupPage
  }

  @discardableResult
  func tapTutorial() async throws -> TutorialPage {
    try #require(await tutorialButton.wait(timeout: 5), "tutorialButton should appear")
    let tutorialTitle = app.staticTexts["How to Use IP Inbound"]
    // Try tapping the button up to 3 times (may fail if another app interrupts)
    for attempt in 0..<3 {
      if attempt > 0 {
        // Re-activate our app in case another app stole focus; activate() returns once it is frontmost.
        app.activate()
      }
      if tutorialButton.isHittable {
        tutorialButton.tap()
      } else {
        // Fallback: tap via coordinate to bypass hittability check
        tutorialButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
      if await tutorialTitle.wait(timeout: 3) { break }
    }
    return TutorialPage(app: app)
  }

  @discardableResult
  func selectTarget(named name: String) async throws -> TargetSetupPage {
    let cell = await targetCell(named: name)
    try #require(cell != nil, "Target '\(name)' should exist in list")
    if let cell { cell.forceTap() }
    return TargetSetupPage(app: app)
  }

  /// Pop the master navigation stack back to the target list, one nav-bar back
  /// tap at a time, until `addTargetButton` is showing. A list in a sidebar beside
  /// the detail is already showing, unless the Fly screen has hidden the sidebar,
  /// which leaving it restores. Each iteration waits for the next state rather than
  /// sleeping a fixed interval: `addTargetButton.wait(timeout:)` is the loop's settle.
  @discardableResult
  func navigateBackToList() async -> Self {
    for _ in 0..<6 {
      if await addTargetButton.wait(timeout: 1) { break }
      let backButton = app.buttons["BackButton"]
      guard await backButton.wait(timeout: 3) else { break }
      if backButton.isHittable {
        backButton.tap()
      } else {
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
    }
    return self
  }

  func deleteTarget(named name: String) async {
    // Match the swipe-action Delete button only — exclude the numeric/coordinate
    // keypad's backspace (accessibilityIdentifier `keypad-Delete`, label "Delete"),
    // which stays in the iPad split-view detail pane during sidebar cleanup.
    let swipeActionDelete = NSPredicate(
      format: "label == %@ AND NOT (identifier BEGINSWITH %@)",
      "Delete",
      "keypad-"
    )
    var iterations = 0
    while iterations < 5 {
      iterations += 1
      guard let cell = await findCell(named: name) else { break }
      // A cell that XCUIAutomation reports with an infinite frame raises an exception when swiped.
      guard !cell.frame.isInfinite, !cell.frame.isNull else { break }
      // On iPad, sidebar cells may have empty visible frame — use coordinate-based swipe
      let start = cell.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
      let end = cell.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
      start.press(forDuration: 0.1, thenDragTo: end)
      let deleteButton = app.buttons.matching(swipeActionDelete).firstMatch
      if await deleteButton.wait(timeout: 2) {
        deleteButton.tap()
        _ = await deleteButton.waitUntilGone(timeout: 2)
        // Wait for the removed row's text to leave the hierarchy (the deletion
        // animation finishing) rather than sleeping a fixed interval before
        // re-querying for any remaining duplicate.
        _ = await app.staticTexts[name].firstMatch.waitUntilGone(timeout: 2)
      }
    }
  }

  func targetCell(named name: String) async -> XCUIElement? {
    await findCell(named: name)
  }

  func cellContainsTimeText(named name: String) async -> Bool {
    guard let cell = await targetCell(named: name) else { return false }
    // swiftlint:disable:next force_try
    let timePattern = try! NSRegularExpression(pattern: #"\d{1,2}:\d{2}(\s*(AM|PM|am|pm))?"#)
    for i in 0..<cell.staticTexts.count {
      let label = cell.staticTexts.element(boundBy: i).label
      if timePattern.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)) != nil {
        return true
      }
    }
    return false
  }

  // MARK: - Private

  /// The cell showing `name`, matched by its text rather than its row so that it still resolves
  /// to the same target while a deletion shifts the rows around it.
  private func findCell(named name: String) async -> XCUIElement? {
    let cell = app.cells.containing(.staticText, identifier: name).firstMatch
    return await cell.wait(timeout: 5) ? cell : nil
  }
}
