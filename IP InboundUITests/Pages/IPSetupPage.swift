import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

struct IPSetupPage: Page {
  private static let keyboardDoneButton = "MeasurementKit.NumericField.done"

  let app: XCUIApplication

  var isDisplayed: Bool {
    get async {
      await app.buttons["timeOnTargetButton"].wait(timeout: 5)
    }
  }

  // MARK: - Elements

  var offsetBearingField: XCUIElement { app.textFields["offsetBearingField"] }
  var bearingReferencePicker: XCUIElement {
    app.segmentedControls["offsetBearingReferencePicker"]
  }
  var offsetDistanceField: XCUIElement { app.textFields["offsetDistanceField"] }
  var offsetTimeField: XCUIElement { app.textFields["offsetTimeField"] }
  var distanceUnitPicker: XCUIElement { app.segmentedControls["distanceUnitPicker"] }
  var groundSpeedField: XCUIElement { app.textFields["groundSpeedField"] }
  var speedUnitPicker: XCUIElement { app.segmentedControls["speedUnitPicker"] }
  var targetSetupButton: XCUIElement { app.buttons["targetSetupButton"] }
  var timeOnTargetButton: XCUIElement { app.buttons["timeOnTargetButton"] }
  var offsetTypePicker: XCUIElement {
    app.segmentedControls["offsetTypePicker"]
  }

  // MARK: - Inbound label

  func inboundLabel() async -> String? {
    let predicate = NSPredicate(format: "label BEGINSWITH 'Inbound:'")
    let match = app.staticTexts.element(matching: predicate)
    if await match.wait(timeout: 3) {
      return match.label
    }
    return nil
  }

  // MARK: - Actions

  func enterBearing(_ value: String) async throws {
    let field = await scrollToVisible(offsetBearingField) ?? offsetBearingField
    try #require(await field.wait(timeout: 5), "Bearing field should appear")
    try await enterNumber(value, into: field)
  }

  func selectBearingReference(_ reference: String) async throws {
    let picker = await scrollToVisible(bearingReferencePicker) ?? bearingReferencePicker
    try #require(await picker.wait(timeout: 3), "Bearing reference picker should appear")
    picker.buttons[reference].forceTap()
  }

  func enterOffsetDistance(_ value: String) async throws {
    let field = await scrollToVisible(offsetDistanceField) ?? offsetDistanceField
    try #require(await field.wait(timeout: 3), "Offset distance field should appear")
    try await enterNumber(value, into: field, roundsToWholeNumber: true)
  }

  /// Commit a pending offset-distance edit by moving focus to another field.
  /// numberPad keyboards have no Return key, and on the iPad the form fits
  /// without scrolling, so the keyboard can't be dismissed by tapping a blank
  /// area or swiping — only a focus change ends editing and writes the
  /// `TextField(value:format:)` binding.
  func commitOffsetDistance() async {
    let target = await scrollToVisible(offsetBearingField) ?? offsetBearingField
    await offsetDistanceField.commitByMovingFocus(to: target)
  }

  func enterOffsetTime(_ value: String) async throws {
    let field = await scrollToVisible(offsetTimeField) ?? offsetTimeField
    try #require(await field.wait(timeout: 3), "Offset time field should appear")
    try await enterNumber(value, into: field, roundsToWholeNumber: true)
  }

  func selectOffsetType(_ type: String) async throws {
    let picker = await scrollToVisible(offsetTypePicker) ?? offsetTypePicker
    try #require(await picker.wait(timeout: 3), "Offset type picker should appear")
    picker.buttons[type].forceTap()
  }

  func enterGroundSpeed(_ value: String) async throws {
    let field = await scrollToVisible(groundSpeedField) ?? groundSpeedField
    try #require(await field.wait(timeout: 3), "Ground speed field should appear")
    try await enterNumber(value, into: field)
  }

  private func enterNumber(
    _ value: String,
    into field: XCUIElement,
    roundsToWholeNumber: Bool = false
  ) async throws {
    await field.clearAndType(
      value,
      app: app,
      replacingSelection: true,
      doneButtonIdentifier: Self.keyboardDoneButton
    )
    try await finishEditing(field)

    let expected = Double(value).map { roundsToWholeNumber ? $0.rounded() : $0 }
    try #require(expected != nil, "Numeric entry should contain a number")
    try #require(
      (Double((field.value as? String) ?? "")) == expected,
      "Numeric field should retain the entered value"
    )
  }

  private func finishEditing(_ field: XCUIElement) async throws {
    let focused = NSPredicate(format: "hasKeyboardFocus == true")
    guard focused.evaluate(with: field) else { return }

    let doneButton = app.buttons[Self.keyboardDoneButton].firstMatch
    try #require(await doneButton.wait(timeout: ScaledTimeouts.short))
    try #require(doneButton.isVisible, "Keyboard Done button should be on screen")
    doneButton.forceTap()
    try #require(
      await field.waitFor(NSPredicate(format: "hasKeyboardFocus == false")),
      "Numeric field should finish editing"
    )
    let numberPadKey = app.keyboards.keys["1"].firstMatch
    let numberPadCovers = numberPadKey.exists && numberPadKey.isHittable
    if numberPadCovers {
      try #require(
        await numberPadKey.waitFor(NSPredicate(format: "exists == false OR isHittable == false")),
        "Number pad should stop covering IP setup"
      )
    }
  }

  @discardableResult
  func tapTimeOnTarget() async -> TOTSetupPage {
    await tapButton("timeOnTargetButton", toReveal: app.segmentedControls["timeDisplayModePicker"])
    return TOTSetupPage(app: app)
  }

  @discardableResult
  func tapBackToTargetSetup() async -> TargetSetupPage {
    await tapButton("targetSetupButton", toReveal: app.textFields["targetNameField"])
    return TargetSetupPage(app: app)
  }
}
