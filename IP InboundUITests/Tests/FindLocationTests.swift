import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

// Exercises the Find-Location search/select flow reached from target setup.
//
// Limitation: the production search path (`SearchCompleter`/`FindLocationView`)
// drives live `MKLocalSearchCompleter` and `MKLocalSearch`, and the app exposes
// no injection for search RESULTS (only location *fixes* are injectable via
// `UITEST_LOCATION`). These tests therefore depend on live MapKit returning
// suggestions for a well-known query. Where results are unavailable the test
// asserts on deterministic UI behavior (search field focus, suggestions list
// population) rather than on a specific place, and the selection assertion
// checks that the target *changed* from its seeded value rather than matching
// an exact MapKit-provided string.
@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class FindLocationTests: UITestCase {

  // MARK: - Type Properties

  private static let searchQuery = "San Francisco International Airport"
  private static let seededTargetName = "New Target"

  // MARK: - Test: search populates suggestions

  @Test
  func `Find location search populates suggestions`() async throws {
    try await launchApp()

    let setup = try await TargetListPage(app: app).createTarget(named: "Find Suggestions")
    let findLocation = await setup.tapFindLocation()
    try #require(await findLocation.isDisplayed, "Find Location sheet should appear")

    try await findLocation.search(for: Self.searchQuery)

    try #require(
      await findLocation.firstSuggestion.wait(timeout: 15),
      "Searching for a well-known place should populate the suggestions list"
    )
    try #require(findLocation.hasSuggestions, "Suggestions list should be non-empty after search")
  }

  // MARK: - Test: selecting a suggestion updates the target

  @Test
  func `Find location selecting suggestion updates target`() async throws {
    try await launchApp()

    let setup = try await TargetListPage(app: app).createTarget(named: "Find Select")

    // A new target seeds its coordinate from the current location fix
    // (San Francisco, per `defaultFix`), so capture that baseline to prove the
    // selection actually changed the target rather than merely existing.
    let seededCoordinates = try await setup.coordinatesLabel()

    let findLocation = await setup.tapFindLocation()
    try #require(await findLocation.isDisplayed, "Find Location sheet should appear")

    try await findLocation.search(for: Self.searchQuery)
    // Confirm a real suggestion landed in the list before tapping; otherwise
    // `selectFirstSuggestion` would tap whatever fallback cell XCUITest
    // returns and the geocode never fires, producing an unactionable assertion
    // failure ("coords didn't change") that we'd misread as a real bug.
    guard await findLocation.firstSuggestion.wait(timeout: 15) else {
      try Test.cancel(
        "MapKit did not return a suggestion within 15s — skipping (test depends on live MKLocalSearchCompleter)"
      )
    }
    let returned = try await findLocation.selectFirstSuggestion()
    try #require(
      await returned.isDisplayed,
      "Should return to target setup after selecting a suggestion"
    )

    // The selected suggestion's title becomes the target name, and its
    // coordinate replaces the seeded one. Wait for the coordinate label to
    // change (the lookup is asynchronous), then assert both fields reflect the
    // selection.
    let updatedCoordinates = try await waitForCoordinatesLabelToChange(
      from: seededCoordinates,
      on: returned
    )
    try #require(
      seededCoordinates != updatedCoordinates,
      "Selecting a location should replace the seeded coordinate"
    )

    let updatedName = try await nameFieldValue()
    try #require(!updatedName.isEmpty, "Target name should be populated from the selection")
    try #require(
      updatedName != Self.seededTargetName,
      "Selecting a location should replace the seeded target name"
    )
  }

  // MARK: - Helpers

  // Waits until the displayed coordinates label differs from `previous`
  // (the coordinate lookup is asynchronous) and returns the new value.
  // Returns the last observed value if it never changes within the timeout.
  private func waitForCoordinatesLabelToChange(
    from previous: String,
    on page: TargetSetupPage,
    timeout: TimeInterval = 30
  ) async throws -> String {
    let coords = app.buttons["targetCoordinates"]
    _ = await coords.waitFor(NSPredicate(format: "label != %@", previous), timeout: timeout)
    return try await page.coordinatesLabel()
  }

  private func nameFieldValue() async throws -> String {
    let field = app.textFields["targetNameField"]
    try #require(await field.wait(timeout: 5), "Target name field should exist")
    return (field.value as? String) ?? ""
  }
}
