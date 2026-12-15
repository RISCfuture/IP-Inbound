import AppIntentsTesting
import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

/// Runs the app's intents the way Siri and Shortcuts do: out of process, against the installed app.
///
/// Enabled only by the `App Intents` plan, and so kept out of CI: the intents are delivered by the
/// system to the app by bundle identifier, which needs the test runner and the app signed by the
/// same team.
@Suite(.inAppIntentsRun, .locationPermission, .terminatesApp)
final class AppIntentsTests: UITestCase {

  // MARK: - Type Properties

  private static let definitions = IntentDefinitions(bundleIdentifier: "codes.tim.IP-Inbound")

  // Ahead of the seeded target's 18:00Z time on target, so its run is live when the Fly screen opens.
  private static let beforeSeededTOT = "2026-05-18T17:50:00.000Z"

  // MARK: - Helpers

  /// Launches the app holding the seeded "Flythrough" target, so an intent run while it is up is
  /// performed by this process and finds the target in its store.
  private func launchWithSeededTarget() async {
    app = XCUIApplication()
    app.launchArguments.append("-UITests")
    app.launchEnvironment["UITEST_NOW"] = Self.beforeSeededTOT
    app.launchEnvironment["UITEST_LOCATION"] = Self.defaultFix
    app.launchEnvironment["UITEST_SEED_TARGET"] = "1"
    app.resetAuthorizationStatus(for: .location)
    await app.launchAndWaitUntilReady(readyElement: { TargetListPage(app: $0).listView })
  }

  /// The seeded target as the app's entity query hands it to Siri.
  private func seededTarget() async throws -> AnyAppEntity {
    let matches = try await Self.definitions.entities["TargetEntity"].entities(
      matching: "Flythrough"
    )
    return try #require(matches.first, "The entity query should find the seeded target")
  }

  // MARK: - Tests

  @Test
  func `Fly target intent opens the target's fly screen`() async throws {
    await launchWithSeededTarget()
    let target = try await seededTarget()

    try await Self.definitions.intents["FlyTargetIntent"].makeIntent(target: target).run()

    let fly = FlyPage(app: app)
    try #require(await fly.isDisplayed, "Flying a target should open its Fly screen")

    let setup = TargetSetupPage(app: app)
    let didLeave = await fly.tapButton("BackButton", toReveal: setup.defineIPButton)
    try #require(didLeave, "Back should leave the Fly screen")
    try #require(
      !(await fly.isDisplayed),
      "The Fly screen should stay closed once the pilot leaves it"
    )
  }
}
