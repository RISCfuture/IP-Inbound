import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class LaunchTests: UITestCase {

  // MARK: - Tests

  /// Launches the app, captures a launch screenshot, and verifies the app reached its real initial
  /// screen — the target list — by asserting its `addTargetButton`. A blank or crashed launch would
  /// fail this assertion.
  @Test
  func `launches to the target list`() async throws {
    try await launchApp()

    let list = TargetListPage(app: app)
    list.captureScreenshot(name: "Launch Screen")

    try #require(
      await list.isDisplayed,
      "App should launch to the target list with its “Add Target” button"
    )
  }
}
