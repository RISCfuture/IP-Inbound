import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

struct CoordinateEntryPage: Page {
  let app: XCUIApplication

  var isDisplayed: Bool {
    get async {
      await app.segmentedControls["coordinateFormatPicker"].wait(timeout: 3)
    }
  }

  // MARK: - Elements

  var formatPicker: XCUIElement { app.segmentedControls["coordinateFormatPicker"] }
  var acceptButton: XCUIElement { app.buttons["Accept"] }
  var cancelButton: XCUIElement { app.buttons["Cancel"] }

  // MARK: - Actions

  func selectFormat(_ format: String) async throws {
    try #require(await formatPicker.wait(timeout: 3), "Format picker should appear")
    formatPicker.buttons[format].forceTap()
  }

  func enterLatLon(
    lat: (direction: String, digits: String),
    lon: (direction: String, digits: String)
  ) async throws {
    try await tapDirection(lat.direction)
    try await enterOnKeypad(lat.digits)
    try await tapDirection(lon.direction)
    try await enterOnKeypad(lon.digits)
  }

  func enterGridCoordinate(_ grid: String) async throws {
    // Wait for keypad to be ready (longer timeout for CI where format switch is slow)
    let firstButton = app.buttons["keypad-1"]
    try #require(await firstButton.wait(timeout: 10), "Grid keypad should appear")
    await firstButton.waitUntilHittable(timeout: 10)
    try await enterOnKeypad(grid)
  }

  @discardableResult
  func tapAccept() async throws -> TargetSetupPage {
    try #require(await acceptButton.wait(timeout: 3), "Accept button should exist")
    // Wait for Accept to be enabled
    if !acceptButton.isEnabled {
      _ = await acceptButton.waitFor(NSPredicate(format: "isEnabled == true"), timeout: 3)
    }
    acceptButton.forceTap()
    return TargetSetupPage(app: app)
  }

  @discardableResult
  func tapCancel() -> TargetSetupPage {
    cancelButton.forceTap()
    return TargetSetupPage(app: app)
  }
}
