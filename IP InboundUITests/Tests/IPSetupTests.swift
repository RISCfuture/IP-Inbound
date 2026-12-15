import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class IPSetupTests: UITestCase {

  // MARK: - Test 18

  @Test
  func `Bearing entry updates inbound track`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Bearing Test")
    let ipPage = try await setup.tapDefineIP()

    try await ipPage.enterBearing("180")

    // Dismiss keyboard by tapping elsewhere
    app.collectionViews.firstMatch.tap()

    // Wait for the inbound label to populate with a computed value rather than
    // sleeping a fixed interval before reading it.
    let inboundLabel = app.staticTexts.element(
      matching: NSPredicate(format: "label BEGINSWITH 'Inbound:'")
    )
    try #require(
      await inboundLabel.wait(timeout: 5),
      "Inbound label should appear after entering bearing"
    )

    let inbound = await ipPage.inboundLabel()
    try #require(inbound != nil, "Inbound label should be visible")
    try #require(
      inbound?.contains("Inbound:") == true,
      "Inbound label should show a computed value, got: \(inbound ?? "nil")"
    )
    // Should not be empty after the "Inbound:" prefix
    let value = inbound?.replacingOccurrences(of: "Inbound:", with: "").trimmingCharacters(
      in: .whitespaces
    )
    try #require(value?.isEmpty != true, "Inbound value should not be empty")

    await navigateFromIPToListAndDelete("Bearing Test")
  }

  // MARK: - Test 19

  @Test
  func `Bearing reference changes inbound value`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "BearingRef Test")
    let ipPage = try await setup.tapDefineIP()

    try await ipPage.enterBearing("180")
    // Dismiss keyboard
    app.collectionViews.firstMatch.tap()

    // Wait for the inbound label to populate before reading the magnetic value.
    let inboundElement = app.staticTexts.element(
      matching: NSPredicate(format: "label BEGINSWITH 'Inbound:'")
    )
    try #require(await inboundElement.wait(timeout: 5), "Inbound label should appear")

    // Read inbound with magnetic (default)
    let inboundMagnetic = await ipPage.inboundLabel()

    // Switch to true and wait for the inbound label to recompute to a value that
    // differs from the magnetic reading rather than sleeping a fixed interval.
    try await ipPage.selectBearingReference("°T")
    try #require(
      await inboundElement.waitFor(
        NSPredicate(
          format: "label BEGINSWITH 'Inbound:' AND label != %@",
          inboundMagnetic ?? ""
        ),
        timeout: 5
      ),
      "Inbound label should recompute after switching to a true bearing reference"
    )

    let inboundTrue = await ipPage.inboundLabel()

    try #require(
      inboundMagnetic != inboundTrue,
      "Inbound value should change between magnetic and true. Magnetic: '\(inboundMagnetic ?? "nil")', True: '\(inboundTrue ?? "nil")'"
    )

    await navigateFromIPToListAndDelete("BearingRef Test")
  }

  // MARK: - Test 20

  @Test
  func `Offset type distance to time`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "OffsetType Test")
    let ipPage = try await setup.tapDefineIP()

    // Distance field should be visible by default
    let distField = ipPage.offsetDistanceField
    try #require(
      await distField.wait(timeout: 3),
      "Distance field should be visible initially"
    )

    // Switch to Time
    try await ipPage.selectOffsetType("Time")

    let timeField = ipPage.offsetTimeField
    try #require(
      await timeField.wait(timeout: 3),
      "Time field should appear after switching"
    )
    // Wait for the distance field to be torn down rather than reading it after a
    // fixed sleep.
    try #require(
      await ipPage.offsetDistanceField.waitUntilGone(timeout: 3),
      "Distance field should be gone after switching to Time"
    )

    // Switch back to Distance
    try await ipPage.selectOffsetType("Distance")

    try #require(
      await ipPage.offsetDistanceField.wait(timeout: 3),
      "Distance field should reappear"
    )

    await navigateFromIPToListAndDelete("OffsetType Test")
  }

  // MARK: - Test 21

  @Test
  func `Offset type value conversion`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Conversion Test")
    let ipPage = try await setup.tapDefineIP()

    // Enter offset distance
    try await ipPage.enterOffsetDistance("5")
    // Commit the value before switching offset type. numberPad has no Return key
    // and the iPad form fits without scrolling, so the keyboard can't be
    // dismissed by tapping a blank area or swiping; moving focus to another
    // field ends editing and writes the binding.
    await ipPage.commitOffsetDistance()
    try #require(
      await ipPage.offsetDistanceField.waitFor(
        NSPredicate(format: "value CONTAINS '5'"),
        timeout: 5
      ),
      "Distance field should retain the entered value"
    )

    // Switch to Time
    try await ipPage.selectOffsetType("Time")

    // Time field should show a non-zero computed value. Wait for the field to
    // appear and then for a non-empty value rather than sleeping.
    let timeField = ipPage.offsetTimeField
    try #require(await timeField.wait(timeout: 3), "Time field should appear")
    try #require(
      await timeField.waitFor(NSPredicate(format: "value != nil AND value != ''"), timeout: 5),
      "Time field should populate with a computed value"
    )
    let timeValue = timeField.value as? String ?? ""
    try #require(!timeValue.isEmpty, "Time field should have a computed value")
    let numericValue = try #require(
      Double(timeValue),
      "Time field should hold a number, got: '\(timeValue)'"
    )
    try #require(numericValue > 0, "Time equivalent should be non-zero")
    // 5 NM at the default 120 kt ground speed is 2.5 min. The field must round
    // to the nearest whole minute rather than surfacing the fractional
    // conversion (e.g. "2.5" or "37.000032").
    try #require(
      numericValue == numericValue.rounded(),
      "Offset time should be rounded to a whole number, got: '\(timeValue)'"
    )

    await navigateFromIPToListAndDelete("Conversion Test")
  }

  // MARK: - Test 22

  @Test
  func `Ground speed entry affects offset time`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Speed Test")
    let ipPage = try await setup.tapDefineIP()

    try await ipPage.enterBearing("180")
    try await ipPage.enterOffsetDistance("5")

    // Set speed to 120 and verify inbound label updates
    try await ipPage.enterGroundSpeed("120")
    // Dismiss keyboard, then wait for the inbound label to populate before
    // reading it.
    app.collectionViews.firstMatch.tap()
    let inboundElement = app.staticTexts.element(
      matching: NSPredicate(format: "label BEGINSWITH 'Inbound:'")
    )
    try #require(
      await inboundElement.wait(timeout: 5),
      "Inbound label should appear with speed 120"
    )

    // Read inbound label with speed 120
    let inbound1 = await ipPage.inboundLabel()
    try #require(inbound1 != nil, "Inbound label should be visible with speed 120")

    // Switch to time view to verify time is computed
    try await ipPage.selectOffsetType("Time")

    let timeField = ipPage.offsetTimeField
    try #require(await timeField.wait(timeout: 3), "Time field should appear")
    try #require(
      await timeField.waitFor(NSPredicate(format: "value != nil AND value != ''"), timeout: 5),
      "Time field should populate with a computed value"
    )
    let timeValue = timeField.value as? String ?? ""
    let numericTime = Double(timeValue) ?? 0
    try #require(
      numericTime > 0,
      "Offset time should be a positive number for 5 NM at 120 kts, got: '\(timeValue)'"
    )

    await navigateFromIPToListAndDelete("Speed Test")
  }

  // MARK: - Test 23

  @Test
  func `Full IP configuration`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Full IP Test")
    let ipPage = try await setup.tapDefineIP()

    try await ipPage.enterBearing("359")
    try await ipPage.selectBearingReference("°T")
    try await ipPage.enterOffsetDistance("4.8")
    try await ipPage.enterGroundSpeed("120")

    let totPage = await ipPage.tapTimeOnTarget()
    try #require(await totPage.isDisplayed, "TOT page should load")

    // Verify time entry is functional (field should exist with default time)
    try #require(
      await totPage.timeEntryField.wait(timeout: 3),
      "Time entry field should be functional"
    )

    // Clean up
    await navigateToListAndDelete("Full IP Test")
  }

  // MARK: - Helper

  private func navigateFromIPToListAndDelete(_ name: String) async {
    await navigateToListAndDelete(name)
  }

  private func navigateToListAndDelete(_ name: String) async {
    let list = TargetListPage(app: app)
    await list.navigateBackToList()
    await list.deleteTarget(named: name)
  }
}
