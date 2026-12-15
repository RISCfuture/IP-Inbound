import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class TargetManagementTests: UITestCase {

  // MARK: - Test 1

  @Test
  func `Create new target`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Alpha")
    try #require(await setup.isDisplayed, "Should be on target setup view")

    // Navigate back and verify target appears in list
    let listPage: TargetListPage
    if !isListBesideDetail {
      listPage = setup.navigateBackToList()
    } else {
      listPage = list
    }
    let cell = await listPage.targetCell(named: "Alpha")
    try #require(cell != nil, "Cell with text 'Alpha' should appear in list")

    // Clean up
    await listPage.deleteTarget(named: "Alpha")
  }

  // MARK: - Test 2

  @Test
  func `Select existing target`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Bravo")
    try #require(await setup.isDisplayed)

    // Go back to list
    let listPage: TargetListPage
    if !isListBesideDetail {
      listPage = setup.navigateBackToList()
    } else {
      listPage = list
    }

    // Select the target
    let reloaded = try await listPage.selectTarget(named: "Bravo")
    let nameField = reloaded.targetNameField
    try #require(await nameField.wait(timeout: 5), "Target name field should appear")
    try #require((nameField.value as? String) == "Bravo", "Target name should be 'Bravo'")

    // Clean up
    await listPage.deleteTarget(named: "Bravo")
  }

  // MARK: - Test 3

  @Test
  func `Delete target removes from list`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)

    // Create Charlie
    let setup1 = try await list.createTarget(named: "Charlie")
    let list1: TargetListPage
    if !isListBesideDetail {
      list1 = setup1.navigateBackToList()
    } else {
      list1 = list
    }

    // Create Delta
    let setup2 = try await list1.createTarget(named: "Delta")
    let list2: TargetListPage
    if !isListBesideDetail {
      list2 = setup2.navigateBackToList()
    } else {
      list2 = list1
    }

    // Delete Charlie
    await list2.deleteTarget(named: "Charlie")

    // Assert Delta remains (check this first since Charlie lookup has a 5s timeout)
    let deltaText = app.staticTexts["Delta"]
    try #require(await deltaText.wait(timeout: 10), "Delta should remain in list")

    // Assert Charlie is gone — wait for its cell to leave the list rather than
    // relying on a fixed settle after the delete animation.
    let charlieText = app.staticTexts["Charlie"]
    try #require(
      await charlieText.waitUntilGone(timeout: 5),
      "Charlie should be deleted"
    )

    // Clean up
    await list2.deleteTarget(named: "Delta")
  }

  // MARK: - Test 4

  @Test
  func `Target list shows coordinates`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "CoordTarget")

    // Enter DD coordinates
    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DD")
    try await coordPage.enterLatLon(
      lat: (direction: "N", digits: "37.12345"),
      lon: (direction: "W", digits: "121.67890")
    )
    let setupReturned = try await coordPage.tapAccept()
    try #require(await setupReturned.isDisplayed)

    // Navigate to list
    let listPage: TargetListPage
    if !isListBesideDetail {
      listPage = setupReturned.navigateBackToList()
    } else {
      listPage = list
    }

    // Assert cell displays coordinate text (format varies based on user preference)
    let cell = await listPage.targetCell(named: "CoordTarget")
    try #require(cell != nil, "Target cell should exist")
    if let cell {
      // Look for a text containing "37" (latitude) and "121" (longitude)
      // The format may be DD (37.12345°), DMS (37° 07′ 24″), etc.
      let predicate = NSPredicate(format: "label CONTAINS '37' AND label CONTAINS '121'")
      let coordText = cell.staticTexts.element(matching: predicate)
      try #require(
        await coordText.wait(timeout: 5),
        "Cell should show coordinates containing '37' and '121'"
      )
    }

    // Clean up
    await listPage.deleteTarget(named: "CoordTarget")
  }

  // MARK: - Test 5

  @Test
  func `Target list shows time on target`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "TOTListTarget")

    // Navigate through IP setup to TOT
    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("090")
    try await ipPage.enterOffsetDistance("5")
    let totPage = await ipPage.tapTimeOnTarget()
    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    // Navigate back to the list (the page object pops the nav stack and waits
    // for the list to appear).
    let listPage = TargetListPage(app: app)
    await listPage.navigateBackToList()
    try #require(await listPage.isDisplayed)

    // Assert cell contains time text
    let cell = await listPage.targetCell(named: "TOTListTarget")
    try #require(cell != nil, "Target cell should exist")
    if let cell {
      let timePredicate = NSPredicate(format: "label CONTAINS '1800' AND label CONTAINS[c] 'Z'")
      let timeText = cell.staticTexts.element(matching: timePredicate)
      try #require(timeText.exists, "Cell should show time containing '1800Z'")
    }

    // Clean up
    await listPage.deleteTarget(named: "TOTListTarget")
  }

  // MARK: - Test 6

  @Test
  func `Empty state shows no target`() async throws {
    try await launchApp()
    guard isListBesideDetail else {
      try Test.cancel("The empty detail pane shows only beside the target list")
    }

    // With no target selected, the detail pane should show "No Target"
    let noTargetText = app.staticTexts["No Target"]
    try #require(
      await noTargetText.wait(timeout: 5),
      "'No Target' should be displayed in detail pane"
    )
  }
}
