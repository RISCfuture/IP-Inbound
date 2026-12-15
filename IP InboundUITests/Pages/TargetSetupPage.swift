import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

struct TargetSetupPage: Page {
  let app: XCUIApplication

  var isDisplayed: Bool {
    get async {
      await app.buttons["defineIPButton"].wait(timeout: 5)
    }
  }

  // MARK: - Elements

  var targetNameField: XCUIElement { app.textFields["targetNameField"] }
  var targetCoordinates: XCUIElement { app.buttons["targetCoordinates"] }
  var setCoordinatesButton: XCUIElement { app.buttons["setCoordinatesButton"] }
  var findLocationButton: XCUIElement { app.buttons["findLocationButton"] }
  var defineIPButton: XCUIElement { app.buttons["defineIPButton"] }

  // MARK: - Actions

  func enterTargetName(_ name: String) async throws {
    let field = await scrollToVisible(targetNameField) ?? targetNameField
    try #require(await field.wait(timeout: 5), "Target name field should appear")
    await field.clearAndType("\(name)\n", app: app)
  }

  func tapCoordinatesToCycleFormat() async throws {
    let coords = await scrollToVisible(targetCoordinates) ?? targetCoordinates
    try #require(await coords.wait(timeout: 3), "Coordinates should be displayed")
    coords.forceTap()
  }

  @discardableResult
  func tapSetCoordinates() async throws -> CoordinateEntryPage {
    let button = await scrollToVisible(setCoordinatesButton) ?? setCoordinatesButton
    try #require(await button.wait(timeout: 3), "Set Coordinates button should appear")
    button.forceTap()
    return CoordinateEntryPage(app: app)
  }

  @discardableResult
  func tapFindLocation() async -> FindLocationPage {
    let button = await scrollToVisible(findLocationButton) ?? findLocationButton
    button.forceTap()
    return FindLocationPage(app: app)
  }

  @discardableResult
  func tapDefineIP() async throws -> IPSetupPage {
    try #require(await defineIPButton.wait(timeout: 5), "Define IP button should appear")
    defineIPButton.forceTap()
    return IPSetupPage(app: app)
  }

  @discardableResult
  func navigateBackToList() -> TargetListPage {
    tapBackButton()
    return TargetListPage(app: app)
  }

  /// Advance an already-configured target through any residual setup pages to
  /// the Fly view. Selecting a configured target usually lands directly on Fly,
  /// but SwiftUI sometimes restores the Define Target / IP / TOT pages across
  /// selection even with `isConfigured == true`; this walks whichever forward
  /// links are present (each guarded by an existence wait, never a fixed sleep).
  @discardableResult
  func advanceThroughSetupToFly() async -> FlyPage {
    if await defineIPButton.wait(timeout: 2) {
      defineIPButton.tap()
    }
    if await app.buttons["timeOnTargetButton"].wait(timeout: 2) {
      app.buttons["timeOnTargetButton"].tap()
    }
    if await app.buttons["flyButton"].wait(timeout: 2) {
      app.buttons["flyButton"].tap()
    }
    return FlyPage(app: app)
  }

  // MARK: - Queries

  func coordinatesLabel() async throws -> String {
    let coords = await scrollToVisible(targetCoordinates) ?? targetCoordinates
    try #require(await coords.wait(timeout: 5), "Coordinates should be displayed")
    return coords.label
  }
}
