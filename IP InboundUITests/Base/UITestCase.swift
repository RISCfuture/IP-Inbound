import CoreLocation
import Foundation
import Testing
import UIKit
import XCUIAutomation
import XCUITestKit

extension Trait where Self == SystemAlertHandling {
  /// Grants the location prompt, which can appear at any point a test touches the app.
  /// XCUIAutomation's default handler taps "Don't Allow", which breaks the tests.
  static var locationPermission: Self {
    .handlingSystemAlerts(buttonLabels: ["Allow While Using App"])
  }
}

extension Trait where Self == ConditionTrait {
  /// Runs the suite only in the `App Intents` plan, which sets `RUN_APP_INTENTS_TESTS`. A plan's
  /// `selectedTests` cannot pick Swift Testing tests, so the plan marks its run with the variable
  /// and the suites sort themselves by it.
  static var inAppIntentsRun: Self {
    .enabled(
      if: ProcessInfo.processInfo.environment["RUN_APP_INTENTS_TESTS"] != nil,
      "Only the `App Intents` plan runs the intents."
    )
  }

  /// Keeps the suite out of the `App Intents` plan's run.
  static var outsideAppIntentsRun: Self {
    .disabled(
      if: ProcessInfo.processInfo.environment["RUN_APP_INTENTS_TESTS"] != nil,
      "The `App Intents` plan runs only the intents."
    )
  }
}

/// Terminates the app under test when a test ends, so the next test launches a fresh process
/// rather than reusing the previous one.
struct TerminatesApp: TestTrait, SuiteTrait, TestScoping {
  var isRecursive: Bool { true }

  @concurrent
  func provideScope(
    for _: Test,
    testCase _: Test.Case?,
    performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    do {
      try await function()
    } catch {
      await terminateApp()
      throw error
    }
    await terminateApp()
  }

  @MainActor
  private func terminateApp() {
    XCUIApplication().terminate()
  }
}

extension Trait where Self == TerminatesApp {
  static var terminatesApp: Self { Self() }
}

/// The launch and location harness the UI test suites share. Suites subclass it and carry
/// ``locationPermission`` and ``terminatesApp``.
@MainActor
class UITestCase {

  // MARK: - Type Properties

  // ISO-8601 with fractional seconds — matches `UITestClock` parsing.
  static let uiTestNowFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()

  // Default static fix: San Francisco, speed 0 → guidance stays in countdown mode.
  static let defaultFix = "37.7749,-122.4194,0,0,0"

  // MARK: - Instance Properties

  var app: XCUIApplication!

  /// Whether the launched app shows the target list in a sidebar beside the detail rather than in a
  /// stack. Read once the list is up, since the Fly screen hides the sidebar.
  private(set) var isListBesideDetail = false

  // MARK: - Initialization

  init() {}

  // MARK: - Methods

  func launchApp(
    now: Date? = nil,
    location: String? = defaultFix,
    path: String? = nil
  ) async throws {
    let knownApps = ["codes.tim.FART"]
    for bundleID in knownApps {
      let other = XCUIApplication(bundleIdentifier: bundleID)
      if other.state != .notRunning { other.terminate() }
    }

    if UIDevice.current.userInterfaceIdiom == .pad {
      XCUIDevice.shared.orientation = .landscapeLeft
    }

    app = XCUIApplication()
    app.launchArguments.append("-UITests")
    if let now {
      app.launchEnvironment["UITEST_NOW"] = Self.uiTestNowFormatter.string(from: now)
    }
    if let path {
      app.launchEnvironment["UITEST_LOCATION_PATH"] = path
    } else if let location {
      app.launchEnvironment["UITEST_LOCATION"] = location
    }
    app.resetAuthorizationStatus(for: .location)
    await app.launchAndWaitUntilReady(readyElement: { TargetListPage(app: $0).listView })
    // A scripted feed never constructs a CLLocationManager, so there is no prompt to wait out.
    if location == nil && path == nil { await handleLocationPermissionIfNeeded() }
    isListBesideDetail = try await readListLayout()
  }

  func setSimulatedLocation(latitude: Double, longitude: Double) {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: latitude, longitude: longitude)
    )
  }

  func setSimulatedLocation(_ location: CLLocation) {
    XCUIDevice.shared.location = XCUILocation(location: location)
  }

  func handleLocationPermissionIfNeeded() async {
    // Tap the location prompt's "Allow While Using App" on SpringBoard directly,
    // at this known point in the flow, without depending on a follow-up
    // interaction (unlike `addUIInterruptionMonitor`). Safe to call defensively:
    // returns without failing if no prompt is present.
    await SystemAlert.dismiss(labels: ["Allow While Using App"])
  }

  private func readListLayout() async throws -> Bool {
    let list = TargetListPage(app: app)
    try #require(
      await list.listView.wait(timeout: ScaledTimeouts.element),
      "The target list should be on screen after launch, to read the layout from"
    )
    return list.isBesideDetail
  }
}
