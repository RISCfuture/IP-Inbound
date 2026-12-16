import Foundation
import Testing
import XCUIAutomation
import XCUIPromoKit
import XCUITestKit

/// Plays the App Store preview's script while `promokit record flythrough` films the simulator.
///
/// The take briefs a target, then flies it: each phase of the flight is its own launch on the
/// harness's pinned clock, made off camera. The take keeps the stretches worth showing and files
/// each under the scene `promo/storyboard.json` frames. The take is filmed in light appearance,
/// whichever appearance the simulator was left in. Outside `promokit record`, the test skips.
@Suite(.terminatesApp, .tags(.promo))
final class PreviewRecording {
  private static let tapLanding: TimeInterval = 0.3
  private static let pageSettle: TimeInterval = 1.0
  private static let keySettle: TimeInterval = 0.12
  private static let phaseHold: TimeInterval = 3.0
  private static let keystroke: TimeInterval = 0.07

  /// `UITEST_LOCATION`: the target's own coordinate, which a new target is created at.
  private static let targetFix = "36.772367,-115.453840,1060,0,0"
  /// `UITEST_LOCATION`: short of the IP on the 179° inbound course at 120 kn.
  private static let preIPFix = "36.853375,-115.593249,1502,179,62"

  /// The IP's distance from the target in nautical miles, whole because the field takes digits only.
  private static let ipDistance = "5"

  /// The seeded TOT, 18:00Z, as the keypad takes it in the target's local time (PDT).
  private static let totDigits = "110000"

  /// `UITEST_LOCATION_PATH` for the run-in, launched `runInLead` seconds before TOT. The aircraft
  /// holds 250 m left of the 179° run-in at 50 m/s, six seconds late; from TOT − 24 s it cuts back
  /// onto the course and adds speed in steps, settling at 70 m/s on the course at TOT − 12 s and
  /// crossing the target on the TOT.
  private static let runInLead: TimeInterval = 90
  private static let runInTrack = """
    [{"t":0,"lat":36.81574,"lon":-115.452021,"crs":179,"spd":50},
     {"t":66,"lat":36.78605,"lon":-115.451376,"crs":199,"spd":54},
     {"t":69,"lat":36.784672,"lon":-115.451967,"crs":199,"spd":58},
     {"t":72,"lat":36.783192,"lon":-115.452602,"crs":199,"spd":62},
     {"t":75,"lat":36.781609,"lon":-115.453281,"crs":199,"spd":66},
     {"t":78,"lat":36.779924,"lon":-115.454004,"crs":179,"spd":70},
     {"t":90,"lat":36.772367,"lon":-115.45384,"crs":179,"spd":70},
     {"t":100,"lat":36.766069,"lon":-115.453703,"crs":179,"spd":70}]
    """
  /// Seconds into the run-in track the convergence is filmed from, just before the turn back
  /// onto the course.
  private static let convergenceStart: TimeInterval = 63

  private let app = XCUIApplication()
  private var take: PromoTake!

  @Test
  func `records the preview`() async throws {
    take = try PromoTake(app: app, tapLanding: Self.tapLanding)
    XCUIDevice.shared.appearance = .light
    await launch(
      now: UITestHarness.iso(offsetMinutes: -30),
      position: .fix(Self.targetFix),
      seeded: false
    )
    try take.startRolling()

    await take.scene("target") { await defineTarget() }
    await take.scene("ip") { await defineIP() }
    await take.scene("tot") { await enterTimeOnTarget() }

    try await relaunchOnFlyView(
      now: UITestHarness.iso(offsetMinutes: -15),
      position: .fix(Self.preIPFix)
    )
    await take.scene("push") { await take.hold(Self.phaseHold) }

    try await relaunchOnFlyView(
      now: UITestHarness.iso(offsetMinutes: -7),
      position: .fix(Self.preIPFix)
    )
    await take.scene("speed") { await take.hold(Self.phaseHold) }

    let runInStarted = try await relaunchOnFlyView(
      now: UITestHarness.iso(offsetSeconds: -Int(Self.runInLead)),
      position: .track(Self.runInTrack)
    )
    await wait(until: runInStarted.addingTimeInterval(Self.convergenceStart))
    try await take.scene("converge") { try await take.keep { try await waitForPass() } }
    try? await Task.sleep(for: .milliseconds(500))
    try await take.scene("pass") { try await take.holdOnScreenshot(Self.phaseHold + 1) }

    try take.finish()
  }

  // MARK: - Briefing

  /// Adds a target at the aircraft's position and names it.
  private func defineTarget() async {
    await take.tap(app.buttons["addTargetButton"], settle: Self.pageSettle)
    await typeFresh(UITestHarness.seedTargetName, into: "targetNameField")
    await take.hold(0.8)
  }

  /// Places the IP by bearing and distance from the target.
  private func defineIP() async {
    await take.tap(app.buttons["defineIPButton"], settle: Self.pageSettle)
    await typeFresh(String(Int(LocationHelper.IPBearingTrue)), into: "offsetBearingField")
    await take.tap(app.buttons["offsetBearingTrue"], settle: 0.4)
    await typeFresh(Self.ipDistance, into: "offsetDistanceField")
    await take.hold(0.6)
  }

  /// Keys in the time on target, in the target's local time.
  private func enterTimeOnTarget() async {
    await take.tap(app.buttons["timeOnTargetButton"], settle: Self.pageSettle)
    app.segmentedControls["timeDisplayModePicker"].buttons["Target Local"].tap()
    for digit in Self.totDigits {
      await take.tap(app.buttons["keypad-\(digit)"], settle: Self.keySettle)
    }
    await take.hold(1.0)
  }

  /// Empties and focuses a field off camera, then types `text` into it on camera a key at a time.
  private func typeFresh(_ text: String, into identifier: String) async {
    let field = await app.collectionViews.firstMatch.makeVisible(
      element: app.textFields[identifier]
    )!
    field.tap()
    field.tap(withNumberOfTaps: 3, numberOfTouches: 1)
    field.typeText(XCUIKeyboardKey.delete.rawValue)
    await take.keep {
      for character in text {
        field.typeText(String(character))
        try? await Task.sleep(for: .seconds(Self.keystroke))
      }
    }
  }

  // MARK: - Flying

  @discardableResult
  private func launch(now: String, position: UITestHarness.Position, seeded: Bool = true) async
    -> Date
  {
    app.launchArguments = []
    app.launchEnvironment = [:]
    let launched = Date.now
    await UITestHarness.launch(app, now: now, position: position, seedTarget: seeded)
    return launched
  }

  /// Relaunches on the seeded target's Fly screen, off camera, returning when the app was launched:
  /// the moment its pinned clock reads `now`.
  @discardableResult
  private func relaunchOnFlyView(now: String, position: UITestHarness.Position) async throws -> Date
  {
    app.terminate()
    let launched = await launch(now: now, position: position)
    try await UITestHarness.openFlyView(in: app)
    try #require(
      await app.descendants(matching: .any)["flyView"].wait(timeout: 10),
      "Fly screen should open"
    )
    return launched
  }

  private func waitForPass() async throws {
    try #require(
      await app.staticTexts["Past Target"].wait(timeout: Self.runInLead),
      "The pass report should appear once the track crosses the target"
    )
  }

  private func wait(until moment: Date) async {
    let remaining = moment.timeIntervalSinceNow
    if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
  }
}
