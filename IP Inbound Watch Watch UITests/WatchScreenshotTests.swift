import Testing
import XCUITestKit

/// Captures the watch app's marketing screens for the App Store. Each test launches one
/// deterministic state through `WatchAppScreen` and saves the screen as a result-bundle attachment;
/// the `watch_screenshots` fastlane lane exports them. watchOS renders dark-only, so there is a
/// single set rather than the iPhone's light/dark split.
@Suite(.terminatesApp)
struct WatchScreenshotTests {
  @Test
  func `screenshot of the CDI`() async throws {
    let screen = WatchAppScreen().launchAirborne(offsetEastNM: 2)
    try await screen.assertCDIVisible()
    await screen.screenshot("1-cdi")
  }

  @Test
  func `screenshot of the countdown`() async throws {
    let screen = WatchAppScreen().launchOnGround()
    try await screen.assertCountdownVisible()
    await screen.screenshot("2-countdown")
  }
}
