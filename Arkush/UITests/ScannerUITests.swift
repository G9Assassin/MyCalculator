import XCTest

final class ScannerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testBothCardSidesProduceOnePagePDF() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-card"].waitForExistence(timeout: 10)); app.buttons["new-card"].tap()
        XCTAssertTrue(app.buttons["side-0"].waitForExistence(timeout: 5)); app.buttons["side-0"].tap(); app.buttons["Тестовий знімок"].tap()
        app.buttons["side-1"].tap(); app.buttons["Тестовий знімок"].tap()
        app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["pdf-info"].label, "1 стор. · PDF")
    }
    func testMultiPageDocumentAndFilter() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-document"].waitForExistence(timeout: 10)); app.buttons["new-document"].tap()
        for _ in 0..<2 { app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap() }
        app.buttons["Редагувати"].firstMatch.tap()
        app.buttons["Сірий"].tap(); app.buttons["Готово"].tap()
        app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["pdf-info"].label, "2 стор. · PDF")
    }
}
