import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class TOTEntryTests: UITestCase {

  // MARK: - Test 14

  @Test
  func `Time entry local`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Local Time Test")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    let totPage = await ipPage.tapTimeOnTarget()

    try await totPage.selectLocalTime()
    try await totPage.enterTime("12:34:56")

    // Navigate back to list
    await navigateFromTOTToList()

    let listPage = TargetListPage(app: app)
    try #require(await listPage.isDisplayed)

    // Cell should show a time value (either local format like "12:34 PM" or Zulu like "1934Z")
    try #require(
      await listPage.targetCell(named: "Local Time Test") != nil,
      "Target cell should exist"
    )
    let hasTime = await listPage.cellContainsTimeText(named: "Local Time Test")
    try #require(hasTime, "Cell should contain a time display")

    await listPage.deleteTarget(named: "Local Time Test")
  }

  // MARK: - Test 15

  @Test
  func `Time entry zulu`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Zulu Time Test")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    let totPage = await ipPage.tapTimeOnTarget()

    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    // Navigate back to list
    await navigateFromTOTToList()

    let listPage = TargetListPage(app: app)
    try #require(await listPage.isDisplayed)

    let cell = await listPage.targetCell(named: "Zulu Time Test")
    try #require(cell != nil, "Target cell should exist")
    if let cell {
      let timePredicate = NSPredicate(format: "label CONTAINS '1800' AND label CONTAINS[c] 'Z'")
      let timeText = cell.staticTexts.element(matching: timePredicate)
      try #require(timeText.exists, "Cell should show '1800Z'")
    }

    await listPage.deleteTarget(named: "Zulu Time Test")
  }

  // MARK: - Test 16

  @Test
  func `Time entry toggle between local and zulu`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Toggle Test")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    let totPage = await ipPage.tapTimeOnTarget()

    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    // Read secondary time string
    let zuluSecondary = totPage.secondaryTimeString()

    // Switch to local and poll until the secondary string recomputes to a value
    // that differs from the Zulu reading rather than sleeping a fixed interval.
    try await totPage.selectLocalTime()
    var localSecondary = totPage.secondaryTimeString()
    let deadline = Date().addingTimeInterval(5)
    while localSecondary == zuluSecondary, Date() < deadline {
      try await Task.sleep(for: .milliseconds(100))
      localSecondary = totPage.secondaryTimeString()
    }

    // The secondary string should change (different timezone abbreviation)
    try #require(
      zuluSecondary != localSecondary,
      "Secondary time should change when toggling. Zulu: '\(zuluSecondary)', Local: '\(localSecondary)'"
    )

    // Clean up
    await navigateFromTOTToList()
    await TargetListPage(app: app).deleteTarget(named: "Toggle Test")
  }

  // MARK: - Test 17

  @Test
  func `Time entry default time is set`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Default TOT Test")

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    let totPage = await ipPage.tapTimeOnTarget()

    // The time entry field should display a non-zero time (30-minute default)
    let entryField = totPage.timeEntryField
    try #require(await entryField.wait(timeout: 3), "Time entry field should appear")
    let label = entryField.label
    try #require(!label.isEmpty, "Time entry should display a default time")
    // Verify it's not all zeros
    let stripped = label.replacingOccurrences(of: ":", with: "").replacingOccurrences(
      of: " ",
      with: ""
    )
    let allZeros = stripped.allSatisfy { $0 == "0" }
    try #require(!allZeros, "Default time should not be all zeros, was: \(label)")

    // Clean up
    await navigateFromTOTToList()
    await TargetListPage(app: app).deleteTarget(named: "Default TOT Test")
  }

  // MARK: - Helper

  private func navigateFromTOTToList() async {
    await TargetListPage(app: app).navigateBackToList()
  }
}
