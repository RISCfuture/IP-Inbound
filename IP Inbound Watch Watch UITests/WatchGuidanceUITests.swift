import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

/// Drives the watch app for UI tests, seeding the flown target and GPS fix through the launch
/// environment so the guidance views render deterministically — without WatchConnectivity or live
/// location (and so without a permission prompt).
struct WatchAppScreen {
  let app = XCUIApplication()

  @discardableResult
  func launchWithoutTarget() -> Self {
    launch(seeding: [:])
  }

  @discardableResult
  func launchOnGround() -> Self {
    launch(seeding: guidanceSeed(speedKnots: 5))
  }

  @discardableResult
  func launchAirborne(offsetEastNM: Double = 0) -> Self {
    launch(seeding: guidanceSeed(speedKnots: 250, offsetEastNM: offsetEastNM))
  }

  func assertPlaceholderVisible(sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await assertVisible("watchPlaceholder", sourceLocation: sourceLocation)
  }

  func assertCountdownVisible(sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await assertVisible("watchCountdown", sourceLocation: sourceLocation)
  }

  func assertCDIVisible(sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await assertVisible("watchCDI", sourceLocation: sourceLocation)
  }

  /// Captures the current watch screen as a named, always-kept attachment in the result bundle,
  /// where the `watch_screenshots` fastlane lane harvests it into the App Store screenshot set.
  func screenshot(_ name: String) async {
    // The simulator's display trails the accessibility tree, furthest on the first launch after
    // it boots, when the screen can still be fading in from the boot logo.
    try? await Task.sleep(for: .seconds(3))
    Attachment.record(XCUIScreen.main.screenshot().pngRepresentation, named: "\(name).png")
  }

  private func guidanceSeed(speedKnots: Int, offsetEastNM: Double = 0) -> [String: String] {
    var seed = [
      "UITEST_WATCH_SEED_TARGET": "1",
      "UITEST_WATCH_TOT_OFFSET": "600",
      "UITEST_WATCH_SPEED_KTS": "\(speedKnots)"
    ]
    if offsetEastNM != 0 {
      seed["UITEST_WATCH_OFFSET_EAST_NM"] = "\(offsetEastNM)"
    }
    return seed
  }

  @discardableResult
  private func launch(seeding environment: [String: String]) -> Self {
    app.launchArguments.append("-UITests")
    for (key, value) in environment { app.launchEnvironment[key] = value }
    app.launch()
    return self
  }

  private func assertVisible(_ identifier: String, sourceLocation: SourceLocation) async throws {
    let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    try #require(
      await element.wait(timeout: 10),
      "Expected “\(identifier)” to be visible",
      sourceLocation: sourceLocation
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

@Suite(.terminatesApp)
struct WatchGuidanceUITests {
  @Test
  func `placeholder shown when no target is flown`() async throws {
    try await WatchAppScreen()
      .launchWithoutTarget()
      .assertPlaceholderVisible()
  }

  @Test
  func `countdown shown while on ground`() async throws {
    try await WatchAppScreen()
      .launchOnGround()
      .assertCountdownVisible()
  }

  @Test
  func `CDI shown when airborne`() async throws {
    try await WatchAppScreen()
      .launchAirborne()
      .assertCDIVisible()
  }
}
