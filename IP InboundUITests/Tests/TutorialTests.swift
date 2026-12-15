import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

@Suite(.outsideAppIntentsRun, .locationPermission, .terminatesApp)
final class TutorialTests: UITestCase {

  // MARK: - Test 35

  @Test
  func `Tutorial shows title`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let tutorial = try await list.tapTutorial()

    try #require(
      await tutorial.tutorialTitle.wait(timeout: 5),
      "'How to Use IP Inbound' title should be displayed"
    )
  }

  // MARK: - Test 36

  @Test
  func `Tutorial contains section headers`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let tutorial = try await list.tapTutorial()

    try #require(await tutorial.hasSectionTitle("Planning"), "'Planning' section should exist")
    try #require(await tutorial.hasSectionTitle("Pre-IP"), "'Pre-IP' section should exist")
    try #require(
      await tutorial.hasSectionTitle("IP-to-Target Run"),
      "'IP-to-Target Run' section should exist"
    )
    try #require(
      await tutorial.hasSectionTitle("Late to Target"),
      "'Late to Target' section should exist"
    )
  }

  // MARK: - Test 37

  @Test
  func `Tutorial dismiss return to list`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let tutorial = try await list.tapTutorial()
    try #require(await tutorial.isDisplayed)

    let returnedList = tutorial.dismiss()
    try #require(
      await returnedList.addTargetButton.wait(timeout: 5),
      "addTargetButton should be on screen after dismissing tutorial"
    )
  }

  // MARK: - Test 38

  @Test
  func `Tutorial dismiss via swipe down`() async throws {
    try await launchApp()
    let list = TargetListPage(app: app)
    let tutorial = try await list.tapTutorial()
    try #require(await tutorial.isDisplayed)

    let returnedList = tutorial.dismissViaSwipeDown()
    try #require(
      await returnedList.addTargetButton.wait(timeout: 5),
      "addTargetButton should be on screen after swipe-down dismiss"
    )
  }
}
