import CoreLocation
import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class NavigationFlowTests: UITestCase {

  // Wait for fly view content (countdown mode expected in test environment)
  private func waitForFlyContent(timeout: TimeInterval = 15) async -> Bool {
    let guidanceMsg = app.staticTexts["Guidance begins once aircraft is moving."]
    if await guidanceMsg.wait(timeout: timeout) { return true }
    let pposIP = app.staticTexts["P.POS → IP"]
    let ipTarget = app.staticTexts["IP → Target"]
    return pposIP.exists || ipTarget.exists
  }

  // Navigate back from fly view to the setup root.
  // In a stack: pops the SetupFlowView off the master nav stack, ending on the
  // target list. Beside a sidebar: rewinds the detail panel's NavigationStack to
  // Define Target — the sidebar returns once the Fly screen is left. Re-selecting
  // the same cell there does not reset the detail (SetupFlowView is `.id`-bound
  // to the target), so the test has to drive this back-traversal explicitly.
  private func navigateBackFromFly() async {
    // Use `targetNameField` (only present on the root TargetSetupView, not on
    // TOT/IP/Fly) so the back loop doesn't stop early. `defineIPButton` also
    // appears on TOTSetupView as a back-to-IP link, so it's not unique enough.
    let exitMarker: XCUIElement =
      isListBesideDetail ? app.textFields["targetNameField"] : app.buttons["addTargetButton"]
    for _ in 0..<6 {
      if await exitMarker.wait(timeout: 1) { break }
      // By identity, not position: on iPad the split view's sidebar toggle shares the
      // navigation bar and sits to the *left* of the back button, so the first button
      // by index is "Hide Sidebar". Tapping that collapses the sidebar instead of
      // navigating, which both strands the traversal and takes `addTargetButton` — the
      // marker for "the list is showing" — out of the hierarchy entirely.
      let backButton = app.buttons["BackButton"]
      guard await backButton.wait(timeout: 3) else { break }
      if backButton.isHittable {
        backButton.tap()
      } else {
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
    }
  }

  // MARK: - Test 24

  @Test
  func `Forward navigation flow`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "NavFlow")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")

    let totPage = await ipPage.tapTimeOnTarget()
    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    await totPage.tapFly()

    // Assert fly view loads (countdown mode expected in test environment)
    try #require(
      await waitForFlyContent(),
      "Fly view content should appear after forward navigation"
    )

    // Clean up
    await navigateBackFromFly()
    await TargetListPage(app: app).deleteTarget(named: "NavFlow")
  }

  // Polls a text field's `value` — re-querying each tick — until it equals `expectedValue`. Avoids
  // both fixed settle sleeps and the stale-snapshot pitfalls of a predicate expectation bound
  // to an element captured mid-navigation-transition.
  private func waitForFieldValue(
    _ field: @autoclosure () -> XCUIElement,
    equals expectedValue: String,
    timeout: TimeInterval = 5
  ) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if let value = field().value as? String, value == expectedValue { return true }
      try? await Task.sleep(for: .milliseconds(200))
    } while Date() < deadline
    return (field().value as? String) == expectedValue
  }

  // MARK: - Test 25

  @Test
  func `Back navigation flow`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "BackNav")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("270")
    try await ipPage.enterOffsetDistance("3")

    // Capture the value the field actually holds before navigating away. This test verifies value
    // RETENTION across back navigation, not data-entry accuracy, so it compares against what was
    // actually entered (numeric keypad entry is flaky on the simulator) rather than a hard-coded
    // expectation.
    let enteredBearing = ipPage.offsetBearingField.value as? String ?? ""
    try #require(
      !enteredBearing.isEmpty,
      "Bearing field should hold a value before navigating away"
    )

    let totPage = await ipPage.tapTimeOnTarget()
    try #require(await totPage.isDisplayed, "TOT page should appear")

    // Go back to IP setup
    await totPage.tapBackToIPSetup()

    // Assert bearing field retains value; wait for it to repopulate after the
    // back navigation rather than sleeping a fixed interval.
    let ipBack = IPSetupPage(app: app)
    _ = await ipBack.scrollToVisible(ipBack.offsetBearingField)
    try #require(await ipBack.offsetBearingField.wait(timeout: 5))
    try #require(
      await waitForFieldValue(ipBack.offsetBearingField, equals: enteredBearing),
      Comment(
        rawValue: "Bearing should retain ‘\(enteredBearing)’ but was: "
          + "‘\(ipBack.offsetBearingField.value as? String ?? "")’"
      )
    )

    // Go back to target setup via the IP Setup page's back button
    let ipBack2 = IPSetupPage(app: app)
    await ipBack2.tapBackToTargetSetup()

    // Wait for the name field to repopulate with the retained value rather than
    // sleeping a fixed interval before reading it.
    let setupBack = TargetSetupPage(app: app)
    try #require(await setupBack.targetNameField.wait(timeout: 5))
    try #require(
      await waitForFieldValue(setupBack.targetNameField, equals: "BackNav"),
      Comment(
        rawValue: "Target name should retain ‘BackNav’ but was: "
          + "‘\(setupBack.targetNameField.value as? String ?? "")’"
      )
    )

    // Clean up
    if !isListBesideDetail {
      _ = setupBack.navigateBackToList()
    }
    await TargetListPage(app: app).deleteTarget(named: "BackNav")
  }

  // MARK: - Test 26

  // Verifies the post-auto-advance contract: re-selecting an already-configured target from the list
  // lands on the setup flow (Define Target), not the fly view. Auto-advance to fly was removed; only
  // the post-pass “Fly <target>” shortcut jumps straight to fly.
  @Test
  func `Configured target lands on setup`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)

    // Fully configure target
    let setup = try await list.createTarget(named: "ConfiguredSetup")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    try await ipPage.enterGroundSpeed("120")

    let totPage = await ipPage.tapTimeOnTarget()
    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    await totPage.tapFly()

    // Wait for fly view to render
    try #require(await waitForFlyContent(), "Fly view should render on first visit")

    // Navigate back to list
    await navigateBackFromFly()

    // Re-select the configured target from the list.
    let listPage = TargetListPage(app: app)
    try #require(await listPage.isDisplayed)
    try await listPage.selectTarget(named: "ConfiguredSetup")

    // A configured target re-selected from the list lands on the setup flow; it does not skip to fly.
    try #require(
      await app.buttons["defineIPButton"].wait(timeout: 15),
      "Re-selecting a configured target should land on the setup flow (Define IP visible)"
    )
    try #require(
      !app.otherElements["flyView"].exists,
      "Re-selecting a configured target must not skip to the fly view"
    )

    // Clean up
    if !isListBesideDetail {
      _ = TargetSetupPage(app: app).navigateBackToList()
    }
    await TargetListPage(app: app).deleteTarget(named: "ConfiguredSetup")
  }

  // MARK: - Test 27

  @Test
  func `New target lands on setup`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "NewSetup")

    // Assert we land on target setup, NOT fly view
    try #require(
      await setup.defineIPButton.wait(timeout: 5),
      "Define IP button should be visible"
    )

    // Verify it's NOT the fly view
    let flyView = app.otherElements["flyView"]
    try #require(!flyView.exists, "Should NOT be on fly view for new target")

    // Clean up
    if !isListBesideDetail {
      _ = setup.navigateBackToList()
    }
    await TargetListPage(app: app).deleteTarget(named: "NewSetup")
  }

  // MARK: - Test 28

  @Test
  func `Navigate back from fly allows reconfig`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Reconfig")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")

    let totPage = await ipPage.tapTimeOnTarget()
    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    await totPage.tapFly()
    try #require(await waitForFlyContent(), "Fly view should render")

    // Go back to TOT via nav bar back button (labeled with previous view's title)
    let backButton = app.navigationBars.buttons["Time on Target"]
    if await backButton.wait(timeout: 3) {
      if backButton.isHittable {
        backButton.tap()
      } else {
        backButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
    } else {
      // Fallback: the back button by identity. Indexing would find iPad's sidebar
      // toggle, which shares the navigation bar and precedes it.
      let fallback = app.buttons["BackButton"]
      if fallback.isHittable {
        fallback.tap()
      } else {
        fallback.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
    }

    // Verify we can see the TOT page (`isDisplayed` waits for the picker to
    // appear, so no fixed settle is needed).
    let totBack = TOTSetupPage(app: app)
    try #require(await totBack.isDisplayed, "Should be on TOT page after back from fly")

    // Go back forward to fly
    await totBack.tapFly()
    try #require(
      await waitForFlyContent(),
      "Fly view should render after reconfig"
    )

    // Clean up
    await navigateBackFromFly()
    await TargetListPage(app: app).deleteTarget(named: "Reconfig")
  }
}
