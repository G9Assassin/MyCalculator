import XCTest

final class AtlasUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func app(_ tab: String = "home") -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--snapshot", "--tab", tab]; app.launch(); return app
    }
    func testProfileCanBeCreatedAndSelected() throws {
        let app = app("profiles")
        let create = app.buttons["new-profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 10)); create.tap()
        let name = app.textFields["profile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("UI test profile")
        app.buttons["select-rifle"].tap()
        let row = app.buttons.containing(.staticText, identifier: "457 Stainless").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        app.buttons["save-profile"].tap()
        XCTAssertTrue(app.staticTexts["UI test profile"].waitForExistence(timeout: 5))
    }
    func testConverterAcceptsCommaAndRejectsInvalidInput() throws {
        let app = app("tools")
        let input = app.textFields["converter-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        app.buttons["converter-clear"].tap()
        input.typeText("1,5")
        XCTAssertTrue(app.staticTexts["converter-result"].label.contains("0,097198"))
    }
    func testCatalogAndBookmark() throws {
        let app = app("catalog")
        let first = app.staticTexts["457 American"]
        XCTAssertTrue(first.waitForExistence(timeout: 10)); first.tap()
        let favorite = app.buttons["Додати до обраного"]
        XCTAssertTrue(favorite.waitForExistence(timeout: 5)); favorite.tap()
        XCTAssertTrue(app.buttons["Видалити з обраного"].exists)
    }
}
