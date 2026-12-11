import XCTest

final class ScannerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testFiveBookletScansProduceThreeA4Pages() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-booklet"].waitForExistence(timeout: 10))
        for _ in 0..<3 { if app.buttons["new-booklet"].isHittable { break }; app.swipeUp() }
        app.buttons["new-booklet"].tap()
        for _ in 0..<5 { app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap() }
        XCTAssertEqual(app.staticTexts["composer-summary"].label, "Сканів: 5 / 40 · Аркушів A4: 3")
        app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["pdf-info"].label, "3 стор. · PDF")
    }
    func testToneControlsPersistAfterCropAndCanReset() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-document"].waitForExistence(timeout: 10)); app.buttons["new-document"].tap()
        app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap()
        app.buttons["Редагувати"].firstMatch.tap()
        app.buttons["reduce-glare"].tap()
        let exposure = app.sliders["tone-exposure"]
        let expectedExposure = exposure.value as? String
        for _ in 0..<4 { if app.sliders["tone-contrast"].isHittable { break }; app.swipeUp() }
        app.sliders["tone-contrast"].adjust(toNormalizedSliderPosition: 0.7)
        let expectedContrast = app.sliders["tone-contrast"].value as? String
        for _ in 0..<4 { if app.buttons["Обрізати"].isHittable { break }; app.swipeUp() }
        app.buttons["Обрізати"].tap()
        XCTAssertTrue(app.navigationBars["Обрізати"].buttons["Готово"].waitForExistence(timeout: 5))
        app.navigationBars["Обрізати"].buttons["Готово"].tap()
        XCTAssertTrue(app.navigationBars["Налаштування скану"].waitForExistence(timeout: 5))
        XCTAssertEqual(exposure.value as? String, expectedExposure)
        XCTAssertEqual(app.sliders["tone-contrast"].value as? String, expectedContrast)
        for _ in 0..<5 { if app.buttons["reset-tones"].isHittable { break }; app.swipeDown() }
        app.buttons["reset-tones"].tap()
        XCTAssertEqual(exposure.value as? String, "+0.00 EV")
        XCTAssertFalse(app.buttons["reset-tones"].isEnabled)
        app.navigationBars["Налаштування скану"].buttons["Готово"].tap()
        app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 15))
    }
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
