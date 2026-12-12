import XCTest

final class ScannerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testFingerDragOrderPersistsAfterSavingAndReopening() throws {
        let app = newDocument(scans: 4)
        app.buttons["reorder-pages"].tap()
        let grid = app.collectionViews["scan-order-grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 10)); XCTAssertEqual(grid.cells.count,4)
        let first = grid.cells.element(boundBy: 0), last = grid.cells.element(boundBy: 3)
        let id = first.identifier
        first.press(forDuration: 1,thenDragTo: last)
        let moved = grid.cells[id]
        let position = NSPredicate(format: "value == %@","Позиція 4 із 4")
        expectation(for: position,evaluatedWith: moved); waitForExpectations(timeout: 10)
        app.navigationBars["Порядок сканів"].buttons["Готово"].tap(); app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["edit-saved"].waitForExistence(timeout: 25)); app.buttons["edit-saved"].tap()
        XCTAssertTrue(app.buttons["reorder-pages"].waitForExistence(timeout: 15)); app.buttons["reorder-pages"].tap()
        XCTAssertTrue(grid.waitForExistence(timeout: 10)); XCTAssertEqual(grid.cells.element(boundBy: 3).identifier,id)
    }
    func testBookletDragScrollsToTheTopAndUpdatesPairLabels() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-booklet"].waitForExistence(timeout: 10))
        for _ in 0..<3 { if app.buttons["new-booklet"].isHittable { break }; app.swipeUp() }; app.buttons["new-booklet"].tap()
        for _ in 0..<10 { app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap() }
        app.buttons["reorder-pages"].tap()
        let grid = app.collectionViews["scan-order-grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        let last = grid.cells.matching(NSPredicate(format: "label == %@","Скан №10")).firstMatch
        for _ in 0..<5 { if last.exists && last.isHittable { break }; grid.swipeUp() }
        XCTAssertTrue(last.exists && last.isHittable)
        let id = last.identifier
        last.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5)).press(forDuration: 1,thenDragTo: grid.coordinate(withNormalizedOffset: CGVector(dx: 0.25,dy: 0.01)),withVelocity: .slow,thenHoldForDuration: 6)
        let moved = grid.cells[id]
        expectation(for: NSPredicate(format: "value != %@","Позиція 10 із 10"),evaluatedWith: moved); waitForExpectations(timeout: 10)
        app.navigationBars["Порядок сканів"].buttons["Готово"].tap()
        XCTAssertEqual(app.staticTexts["composer-summary"].label,"Сканів: 10 / 40 · Аркушів A4: 5")
    }
    private func newDocument(scans: Int = 1) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-document"].waitForExistence(timeout: 10)); app.buttons["new-document"].tap()
        for _ in 0..<scans { app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap() }
        return app
    }
    func testSavedDocumentCanBeReopenedAndExtended() throws {
        let app = newDocument()
        app.buttons["save-pdf"].tap(); XCTAssertTrue(app.buttons["edit-saved"].waitForExistence(timeout: 20))
        app.buttons["edit-saved"].tap(); XCTAssertTrue(app.buttons["add-pages"].waitForExistence(timeout: 15))
        app.buttons["add-pages"].tap(); app.buttons["Тестовий знімок"].tap()
        XCTAssertTrue(app.buttons["save-pdf"].label.contains("Зберегти зміни"))
        app.buttons["save-pdf"].tap()
        // The old viewer exists behind the editing sheet while PDF processing is still running.
        expectation(for: NSPredicate(format: "label == %@","2 стор. · PDF"),evaluatedWith: app.staticTexts["pdf-info"])
        waitForExpectations(timeout: 30)
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 10))
    }
    func testBatchProfileAndExactSearchableExportSize() throws {
        let app = newDocument(scans: 2)
        app.buttons["composer-tools"].tap(); app.buttons["Пакетна обробка й профілі"].tap()
        XCTAssertTrue(app.buttons["batch-apply"].waitForExistence(timeout: 10)); app.buttons["batch-apply"].tap()
        let name = app.textFields["profile-name"]; name.tap(); name.typeText("Test profile")
        app.buttons["save-profile"].tap()
        app.navigationBars["Пакетна обробка"].buttons["Готово"].tap()
        app.buttons["composer-tools"].tap(); app.buttons["Якість і параметри PDF"].tap()
        XCTAssertTrue(app.switches["searchable-pdf"].waitForExistence(timeout: 10)); app.switches["searchable-pdf"].tap()
        app.segmentedControls["export-quality"].buttons["Компактний"].tap()
        for _ in 0..<3 { if app.buttons["estimate-pdf"].isHittable { break }; app.swipeUp() }
        app.buttons["estimate-pdf"].tap(); XCTAssertTrue(app.descendants(matching: .any)["estimated-size"].firstMatch.waitForExistence(timeout: 90))
        app.navigationBars["Експорт PDF"].buttons["Готово"].tap(); app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 20)); XCTAssertEqual(app.staticTexts["pdf-info"].label,"2 стор. · PDF")
    }
    func testShareCopyCanMaskDataAndKeepsSeparateTitle() throws {
        let app = newDocument()
        app.buttons["save-pdf"].tap(); XCTAssertTrue(app.buttons["saved-tools"].waitForExistence(timeout: 20))
        app.buttons["saved-tools"].tap(); app.buttons["Копія для надсилання"].tap()
        XCTAssertTrue(app.textFields["scan-title"].waitForExistence(timeout: 15)); XCTAssertEqual(app.textFields["scan-title"].value as? String,"Копія документа")
        app.buttons["Редагувати"].firstMatch.tap()
        app.buttons["page-tools"].tap(); app.buttons["Закрити дані"].tap()
        let canvas = app.descendants(matching: .any)["privacy-canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15))
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.1,dy: 0.25)).press(forDuration: 0.1,thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.9,dy: 0.4)))
        XCTAssertTrue(app.buttons["Скасувати останню"].isEnabled)
        app.navigationBars["Закрити дані"].buttons["Готово"].tap(); app.navigationBars["Налаштування скану"].buttons["Готово"].tap()
        app.buttons["save-pdf"].tap(); XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.navigationBars["Копія документа"].waitForExistence(timeout: 10))
    }
    func testCustomCameraAddsEachCaptureToBooklet() throws {
        let app = XCUIApplication(); app.launchArguments = ["--uitest"]; app.launch()
        XCTAssertTrue(app.buttons["new-booklet"].waitForExistence(timeout: 10))
        for _ in 0..<3 { if app.buttons["new-booklet"].isHittable { break }; app.swipeUp() }; app.buttons["new-booklet"].tap()
        app.buttons["add-pages"].tap(); app.buttons["Сканувати камерою"].tap()
        XCTAssertTrue(app.buttons["camera-shutter"].waitForExistence(timeout: 10)); app.sliders["camera-exposure"].adjust(toNormalizedSliderPosition: 0.2)
        app.buttons["camera-shutter"].tap(); app.buttons["camera-shutter"].tap(); app.buttons["camera-done"].tap()
        XCTAssertTrue(app.buttons["save-pdf"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["composer-summary"].label,"Сканів: 2 / 40 · Аркушів A4: 1")
        app.buttons["save-pdf"].tap(); XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 20)); XCTAssertEqual(app.staticTexts["pdf-info"].label,"1 стор. · PDF")
    }
    func testOCRTextCanBeRecognizedAndCopied() throws {
        let app = newDocument()
        app.buttons["composer-tools"].tap(); app.buttons["Розпізнати текст"].tap()
        XCTAssertTrue(app.staticTexts["ocr-result"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["ocr-result"].label.uppercased().contains("SAMPLE"))
        app.buttons["copy-ocr"].tap(); XCTAssertEqual(app.buttons["copy-ocr"].label,"Скопійовано")
    }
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
        app.buttons["scan-processing"].tap(); app.buttons["Сірий"].tap(); app.buttons["Готово"].tap()
        app.buttons["save-pdf"].tap()
        XCTAssertTrue(app.buttons["share-pdf"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["pdf-info"].label, "2 стор. · PDF")
    }
}
