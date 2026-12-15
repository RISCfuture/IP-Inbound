import CoreLocation
import XCTest

// swiftlint:disable prefer_nimble
// swiftlint:disable empty_count

final class IP_InboundUITestsLaunchTests: BaseTestCase {
  override nonisolated static var runsForEachTargetApplicationUIConfiguration: Bool {
    false  // Only run once, not for each configuration
  }

  // MARK: - Launch Tests

  // Launches the app, captures a launch screenshot, and verifies the app reached its real initial
  // screen — the target list — by asserting its `addTargetButton`. A blank or crashed launch would
  // fail this assertion.
  @MainActor
  func testLaunch_ReachesTargetList() async throws {
    await launchApp()

    captureLaunchScreenshot()

    let list = TargetListPage(app: app)
    XCTAssertTrue(
      list.isDisplayed,
      "App should launch to the target list with its “Add Target” button"
    )
  }

  // MARK: - Methods

  @MainActor
  private func captureLaunchScreenshot() {
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Launch Screen"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }
}

// swiftlint:enable prefer_nimble
// swiftlint:enable empty_count
