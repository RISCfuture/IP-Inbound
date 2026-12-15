import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class CoordinateEntryTests: UITestCase {

  // MARK: - Test 7

  @Test
  func `Coordinate entry decimal degrees`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "DD Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DD")
    try await coordPage.enterLatLon(
      lat: (direction: "N", digits: "37.12345"),
      lon: (direction: "W", digits: "121.67890")
    )
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(label.contains("N 37.12345°"), "Latitude should be N 37.12345° but was: \(label)")
    try #require(
      label.contains("W 121.67890°"),
      "Longitude should be W 121.67890° but was: \(label)"
    )

    await navigateToListAndDelete("DD Test")
  }

  // MARK: - Test 8

  @Test
  func `Coordinate entry degrees minutes seconds`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "DMS Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DMS")
    try await coordPage.enterLatLon(
      lat: (direction: "N", digits: "37 12 34"),
      lon: (direction: "W", digits: "121 23 45")
    )
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(
      label.contains("N 37° 12′ 34″"),
      "Latitude should be N 37° 12′ 34″ but was: \(label)"
    )
    try #require(
      label.contains("W 121° 23′ 45″"),
      "Longitude should be W 121° 23′ 45″ but was: \(label)"
    )

    await navigateToListAndDelete("DMS Test")
  }

  // MARK: - Test 9

  @Test
  func `Coordinate entry degrees decimal minutes`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "DDM Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DDM")
    try await coordPage.enterLatLon(
      lat: (direction: "N", digits: "37 12.345"),
      lon: (direction: "W", digits: "121 23.456")
    )
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(
      label.contains("N 37° 12.345′"),
      "Latitude should be N 37° 12.345′ but was: \(label)"
    )
    try #require(
      label.contains("W 121° 23.456′"),
      "Longitude should be W 121° 23.456′ but was: \(label)"
    )

    await navigateToListAndDelete("DDM Test")
  }

  // MARK: - Test 10

  @Test
  func `Coordinate entry UTM`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "UTM Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("UTM")
    try await coordPage.enterGridCoordinate("10S 551000 418900")
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(label.contains("10S"), "UTM label should contain '10S' but was: \(label)")

    await navigateToListAndDelete("UTM Test")
  }

  // MARK: - Test 11

  @Test
  func `Coordinate entry MGRS`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "MGRS Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("MGRS")
    try await coordPage.enterGridCoordinate("12U UA 84323 40791")
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(label.contains("12U"), "MGRS label should contain '12U' but was: \(label)")
    try #require(
      !label.contains("10S"),
      "MGRS should not show initial location 10S, was: \(label)"
    )

    await navigateToListAndDelete("MGRS Test")
  }

  // MARK: - Test 12

  @Test
  func `Coordinate entry south east hemisphere`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "SE Test")

    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DD")
    try await coordPage.enterLatLon(
      lat: (direction: "S", digits: "33.86880"),
      lon: (direction: "E", digits: "151.20930")
    )
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    let label = try await returned.coordinatesLabel()
    try #require(label.contains("S 33.86880°"), "Latitude should be S 33.86880° but was: \(label)")
    try #require(
      label.contains("E 151.20930°"),
      "Longitude should be E 151.20930° but was: \(label)"
    )

    await navigateToListAndDelete("SE Test")
  }

  // MARK: - Test 13

  @Test
  func `Coordinate display tap cycles format`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: "Cycle Test")

    // Enter DD coordinates
    let coordPage = try await setup.tapSetCoordinates()
    try await coordPage.selectFormat("DD")
    try await coordPage.enterLatLon(
      lat: (direction: "N", digits: "37.12345"),
      lon: (direction: "W", digits: "121.67890")
    )
    let returned = try await coordPage.tapAccept()
    try #require(await returned.isDisplayed)

    // Starting format is decimal degrees, which uses the degree symbol.
    let degreeSymbol = "°"
    let label1 = try await returned.coordinatesLabel()
    try #require(
      label1.contains(degreeSymbol),
      "Initial label should be decimal degrees but was: '\(label1)'"
    )

    // First tap cycles DD → UTM. Wait for the label to actually change rather
    // than sleeping a fixed interval, then verify it advanced to a grid format
    // (zone-based, no degree symbol).
    try await returned.tapCoordinatesToCycleFormat()
    let label2 = try await waitForCoordinatesLabelToChange(from: label1, on: returned)
    try #require(label1 != label2, "First tap should advance the coordinate format")
    try #require(
      !label2.contains(degreeSymbol),
      "After cycling to UTM the label should be a grid format but was: '\(label2)'"
    )

    // Second tap cycles UTM → MGRS, another distinct grid format.
    try await returned.tapCoordinatesToCycleFormat()
    let label3 = try await waitForCoordinatesLabelToChange(from: label2, on: returned)
    try #require(label2 != label3, "Second tap should advance the coordinate format")
    try #require(
      !label3.contains(degreeSymbol),
      "After cycling to MGRS the label should be a grid format but was: '\(label3)'"
    )

    await navigateToListAndDelete("Cycle Test")
  }

  // MARK: - Helper

  // Waits until the displayed coordinates label differs from `previous`
  // (e.g. after a format-cycle tap) and returns the new value. Returns the
  // last observed value if it never changes within the timeout.
  private func waitForCoordinatesLabelToChange(
    from previous: String,
    on page: TargetSetupPage,
    timeout: TimeInterval = 5
  ) async throws -> String {
    let coords = app.buttons["targetCoordinates"]
    _ = await coords.waitFor(NSPredicate(format: "label != %@", previous), timeout: timeout)
    return try await page.coordinatesLabel()
  }

  private func navigateToListAndDelete(_ name: String) async {
    let setup = TargetSetupPage(app: app)
    if !isListBesideDetail {
      _ = setup.navigateBackToList()
    }
    await TargetListPage(app: app).deleteTarget(named: name)
  }
}
