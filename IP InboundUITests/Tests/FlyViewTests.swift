import CoreLocation
import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class FlyViewTests: UITestCase {

  // MARK: - Type Properties

  // The seeded "Flythrough" target's IP lies ~4.8 NM north of the target on a 179°T run-in axis.
  // A rich fix ~2 NM past the IP, on-axis, heading 179°T at 62 m/s (~120 kn, above the movement
  // threshold) puts `GuidanceHelper` into `.toTarget` — the IP→Target phase that renders the CDI.
  private static let ipToTargetFix = "36.818995,-115.454857,1502,179,62"

  // A stationary (0 m/s) pre-IP fix. Below the 30 kn movement threshold, `GuidanceHelper` stays in
  // `.countdownOnly`; a valid position keeps `pposToTarget` non-nil so the `TOTView` distance
  // readout renders.
  private static let countdownFix = "36.935565,-115.457402,1502,179,0"

  // The same pre-IP position moving at 62 m/s (~120 kn), but with Core Location's `-1` "course
  // unavailable" sentinel in place of a track. `IPTargetMath` refuses to solve a run-in without a
  // usable course, so `FlyView` has no guidance geometry and falls back to `.countdownOnly` — the
  // only route to that state at a speed well above the 30 kn movement threshold.
  private static let noCourseFix = "36.935565,-115.457402,1502,-1,62"

  // The countdown fix's position flown at 62 m/s (~120 kn): on the run-in axis, ~5 NM short of the
  // IP, and moving. Short of the IP is what the stand-down test needs — a run-in already under way
  // keeps its guidance however late it has run.
  private static let shortOfIPMovingFix = "36.935565,-115.457402,1502,179,62"

  // `GuidanceTarget.postTOTGrace`, restated because a UI test runs in its own process and cannot
  // import the app's modules. A run stands down this far past its time on target.
  private static let postTOTGraceSeconds: TimeInterval = 15 * 60

  // How far inside the grace the run is when the Fly screen is reached: long enough that setup
  // navigation cannot eat it on a loaded machine, short enough to keep the test near two minutes.
  private static let standDownMargin: TimeInterval = 90

  // MARK: - Helpers

  @discardableResult
  private func configureTargetAndFly(named name: String) async throws -> FlyPage {
    let list = TargetListPage(app: app)
    let setup = try await list.createTarget(named: name)

    let ipPage = try await setup.tapDefineIP()
    try await ipPage.enterBearing("359")
    try await ipPage.selectBearingReference("°T")
    try await ipPage.enterOffsetDistance("4.8")
    try await ipPage.enterGroundSpeed("120")

    let totPage = await ipPage.tapTimeOnTarget()
    try await totPage.selectZuluTime()
    try await totPage.enterTime("18:00:00")

    return await totPage.tapFly()
  }

  private func cleanUpFromFly(_ name: String) async {
    let list = TargetListPage(app: app)
    await list.navigateBackToList()
    await list.deleteTarget(named: name)
  }

  // Launches with the seeded "Flythrough" target and the given location fix, pinning `UITEST_NOW`
  // `secondsBeforeTOT` ahead of the seeded TOT, then navigates to the Fly view. Mirrors the
  // clock+location harness used by the required-speed tests, walking any residual setup pages that
  // SwiftUI sometimes restores across selection even with `isConfigured == true`.
  private func launchSeededFlythrough(
    fix: String,
    secondsBeforeTOT: TimeInterval
  ) async throws -> FlyPage {
    let tot = try #require(
      Self.uiTestNowFormatter.date(from: "2026-05-18T18:00:00.000Z")
    )
    let now = tot.addingTimeInterval(-secondsBeforeTOT)

    app = XCUIApplication()
    app.launchArguments.append("-UITests")
    app.launchEnvironment["UITEST_NOW"] = Self.uiTestNowFormatter.string(from: now)
    app.launchEnvironment["UITEST_LOCATION"] = fix
    app.launchEnvironment["UITEST_SEED_TARGET"] = "1"
    app.launchEnvironment["UITEST_BYPASS_TOT_RESET"] = "1"
    app.resetAuthorizationStatus(for: .location)
    await app.launchAndWaitUntilReady(readyElement: { TargetListPage(app: $0).listView })

    let list = TargetListPage(app: app)
    try #require(await list.isDisplayed, "Seeded target list should appear")
    let setup = try await list.selectTarget(named: "Flythrough")
    return await setup.advanceThroughSetupToFly()
  }

  // Moving on-axis fix past the IP → `.toTarget` (IP→Target) guidance, which renders the CDI.
  private func launchIntoIPToTarget() async throws -> FlyPage {
    try await launchSeededFlythrough(fix: Self.ipToTargetFix, secondsBeforeTOT: 90)
  }

  // Stationary fix → `.countdownOnly` guidance, whose `TOTView` renders the distance readout.
  private func launchIntoCountdownWithDistance() async throws -> FlyPage {
    try await launchSeededFlythrough(fix: Self.countdownFix, secondsBeforeTOT: 600)
  }

  // Moving fix with no usable course → `IPTargetMath` is nil, so guidance falls back to
  // `.countdownOnly` with no geometry behind it.
  private func launchIntoCountdownWithoutMath() async throws -> FlyPage {
    try await launchSeededFlythrough(fix: Self.noCourseFix, secondsBeforeTOT: 600)
  }

  // Wait for any fly view content to appear after navigating to FlyView.
  // The LocationStreamer in UI test mode delivers a static location, so the
  // fly view should render in countdownOnly mode after a brief delay.
  private func waitForFlyContent(timeout: TimeInterval = 15) async -> Bool {
    // Nothing identifies the phase copy, so the rendered state is recognized by its text.
    let guidanceMsg = app.staticTexts["Guidance begins once aircraft is moving."]
    if await guidanceMsg.wait(timeout: timeout) { return true }

    // Also check for guidance mode texts
    let pposIP = app.staticTexts["P.POS → IP"]
    let ipTarget = app.staticTexts["IP → Target"]
    return pposIP.exists || ipTarget.exists
  }

  // MARK: - Test 29

  @Test
  func `Fly view shows target name`() async throws {
    try await launchApp()
    try await configureTargetAndFly(named: "Echo")

    // Wait for fly view to render (LocationStreamer delivers static location in test mode)
    try #require(await waitForFlyContent(), "Fly view content should appear")

    // In countdownOnly mode, target name is the main title
    let targetNamePredicate = NSPredicate(format: "label CONTAINS[c] %@", "Echo")
    let targetNameText = app.staticTexts.element(matching: targetNamePredicate)
    try #require(
      await targetNameText.wait(timeout: 5),
      "'Echo' should appear as static text in fly view"
    )

    await cleanUpFromFly("Echo")
  }

  // MARK: - Test 30

  @Test
  func `Fly view countdown mode shows guidance message`() async throws {
    try await launchApp()
    try await configureTargetAndFly(named: "GuidanceMsg")

    try #require(await waitForFlyContent(), "Fly view content should appear")

    // In countdownOnly mode, the guidance message is always shown
    let guidanceText = app.staticTexts["Guidance begins once aircraft is moving."]
    try #require(
      await guidanceText.wait(timeout: 5),
      "'Guidance begins once aircraft is moving.' should be displayed in countdown mode"
    )

    await cleanUpFromFly("GuidanceMsg")
  }

  // MARK: - Test 31

  @Test
  func `Fly view countdown mode shows time to TOT`() async throws {
    try await launchApp()
    try await configureTargetAndFly(named: "CountdownTOT")

    try #require(await waitForFlyContent(), "Fly view content should appear")

    // Look for "TO TOT" or "Past TOT" text in countdown
    // Note: CountdownView uses .textCase(.uppercase) so "to TOT" becomes "TO TOT"
    let toTOT = app.staticTexts["TO TOT"]
    let pastTOT = app.staticTexts["Past TOT"]
    let hasCountdownText = await toTOT.wait(timeout: 5) ? true : await pastTOT.wait(timeout: 2)
    try #require(hasCountdownText, "Countdown should contain 'TO TOT' or 'Past TOT' text")

    await cleanUpFromFly("CountdownTOT")
  }

  // MARK: - Test 32

  @Test
  func `Fly view with movement shows CDI`() async throws {
    let flyPage = try await launchIntoIPToTarget()

    // The IP→Target header confirms `.toTarget` guidance is active; the CDI is the navigation
    // display for that phase, which a static-location countdown never renders.
    try #require(
      await app.staticTexts["IP → Target"].wait(timeout: 12),
      "Moving past the IP should enter IP→Target guidance"
    )
    try #require(
      await flyPage.cdi.wait(timeout: 5),
      "CDI should render once the aircraft is moving with active guidance"
    )
  }

  // MARK: - Test 33

  @Test
  func `Fly view post-IP shows IP to target`() async throws {
    _ = try await launchIntoIPToTarget()

    // Past the IP and inbound, the header must read IP→Target — not the pre-IP "P.POS → IP" nor the
    // bypass "P.POS → Target". Assert the specific header and rule out the other phases.
    try #require(
      await app.staticTexts["IP → Target"].wait(timeout: 12),
      "Moving past the IP should show IP→Target guidance"
    )
    try #require(
      !(app.staticTexts["P.POS → IP"].exists),
      "Pre-IP guidance must not be shown once past the IP"
    )
    try #require(
      !(app.staticTexts["P.POS → Target"].exists),
      "IP-bypass guidance must not be shown on the normal IP→Target run-in"
    )
  }

  // MARK: - Test 34

  @Test
  func `Fly view countdown mode shows distance readout`() async throws {
    // `configureTargetAndFly` injects no location, so `pposToTarget` is nil and the TOTView distance
    // readout never renders (the original test asserted nothing here — a no-op `else` branch let it
    // pass silently). The stationary harness puts the app in `.countdownOnly` with a valid position,
    // where the TOTView renders the distance readout (speed hidden); assert it actually appears.
    //
    // Tapping the readout to cycle units (nmi → mi → km) is intentionally not asserted here: it is
    // pinned to the bottom safe-area edge, where the SwiftUI `.onTapGesture` responds to synthesized
    // taps only unreliably (and the cycled unit persists in `@Default`, making the start state
    // non-deterministic across runs). The cycling logic itself is trivial.
    let flyPage = try await launchIntoCountdownWithDistance()

    try #require(
      await flyPage.flyDistanceDisplay.wait(timeout: 12),
      "TOTView distance readout should render in countdown mode"
    )
  }

  // MARK: - Test 35

  // Drives the required-speed callout deterministically via the clock+location
  // harness: a seeded target with a fixed TOT, `UITEST_NOW` placed 7 min before
  // TOT, and a static rich-fix pre-IP heading toward the IP at 35 m/s. Mirrors
  // the "5-fly-pre-ip" screenshot scenario, which puts `FlyView` into
  // `.toIPWithSpeedGuidance`, the mode that renders `TimingView`.
  @Test
  func `Fly view shows required speed for TOT`() async throws {
    // The aircraft is 5 NM north of the IP on the run-in axis (no turn) but flying ~35 m/s — well
    // below the run-in speed — so it reaches the IP more than the on-time window late while still
    // recoverable at max speed. FlyView is therefore in `.toIPWithSpeedGuidance`, and because the
    // arrival sits outside the green on-time window it renders the required-speed callout (which is
    // hidden while on time). The clock ticks from UITEST_NOW, so it is set ~360 s before TOT to keep
    // this off-time, pre-bypass state through navigation and the wait below.
    let flyPage = try await launchSeededFlythrough(
      fix: "36.935565,-115.457402,1502,179,35",
      secondsBeforeTOT: 360
    )
    let requiredSpeed = flyPage.requiredSpeedDisplay
    try #require(
      await requiredSpeed.wait(timeout: 12),
      "Required-speed callout should render in pre-IP speed-guidance mode"
    )
    try #require(
      requiredSpeed.label.localizedCaseInsensitiveContains("req."),
      "Required-speed callout should show the ‘(… req.)’ copy, was ‘\(requiredSpeed.label)’"
    )

    flyPage.captureScreenshot(name: "FlyView-RequiredSpeed")
  }

  @Test
  func `Fly view hides required speed when bypassing IP`() async throws {
    // Off the run-in axis with a large turn still required, this geometry can't make the TOT even
    // at max speed, so FlyView bypasses the IP. The required-speed callout must be hidden there: a
    // finite “req.” speed would wrongly imply the time-on-target is still achievable.
    let flyPage = try await launchSeededFlythrough(
      fix: "36.853375,-115.593249,1502,179,62",
      secondsBeforeTOT: 5 * 60
    )

    // The bypass title confirms the mode; once it’s on screen the timing readout has rendered.
    let bypassTitle = app.staticTexts["P.POS → Target"]
    try #require(
      await bypassTitle.wait(timeout: 12),
      "This geometry should bypass the IP"
    )

    try #require(
      !flyPage.requiredSpeedDisplay.exists,
      "Required-speed callout must be hidden when bypassing the IP"
    )
  }

  // MARK: - Test 36

  @Test
  func `Fly view no usable course keeps countdown readouts`() async throws {
    // With no course to solve from, `FlyView` gets no `IPTargetMath` at all and falls back to the
    // countdown. Distance-to-target and push time are geometry between the position and the target,
    // needing neither speed nor course, so both must survive that fallback.
    let flyPage = try await launchIntoCountdownWithoutMath()

    try #require(
      await flyPage.flyDistanceDisplay.wait(timeout: 12),
      "Distance readout should survive a fix with no usable course"
    )
    // The seeded clock fixes the target time at 18:00:00Z and the run-in at 144 s, so the push
    // time has one right answer whatever zone the host keeps. Reading it as anything else means
    // the readout has been rendered in local time under a `Z`, which it once was.
    try #require(
      flyPage.flyTOTDisplay.label == "1757Z",
      "Push-time readout should survive a fix with no usable course, and state zulu time"
    )

    // At 62 m/s the movement threshold is long passed, so a solved `IPTargetMath` would have put a
    // run-in phase on screen. Its absence is what pins the fallback to the missing course.
    try #require(
      flyPage.guidanceMode == nil,
      "A fix with no usable course has no run-in geometry to show a phase for"
    )
  }

  // MARK: - Test 37

  @Test
  func `Fly view stands down once the run expires`() async throws {
    // Arrives with the run still inside its grace and then touches nothing. A run outlives the
    // screen showing it, so nothing but the clock can end one — and the pilot who pockets the phone
    // on this screen is exactly who the bound is for.
    let flyPage = try await launchSeededFlythrough(
      fix: Self.shortOfIPMovingFix,
      secondsBeforeTOT: Self.standDownMargin - Self.postTOTGraceSeconds
    )
    try #require(await flyPage.isDisplayed, "Fly screen should appear")

    // Past the time on target but inside the grace, the run is still one the pilot may be pressing,
    // so it is still steering. Asserting it here is what makes the wait below a transition rather
    // than a state.
    try #require(
      flyPage.guidanceMode == "P.POS → Target",
      "Inside the grace a lapsed run should still be steering to the target"
    )

    let postPass = PostPassPage(app: app)
    try #require(
      await postPass.waitUntilDisplayed(timeout: Self.standDownMargin + 60),
      "The run should stand itself down once its expiry passes, with no interaction"
    )
    // The target was never crossed — the aircraft is still short of the IP — so the screen must
    // report the time on target gone by, not a pass it did not fly.
    try #require(
      postPass.lapsedTitle.exists,
      "A run that lapsed short of the target should read 'Past TOT', not 'Past Target'"
    )
    try #require(
      flyPage.guidanceMode == nil,
      "No steering guidance should remain once the run has stood down"
    )
  }
}
