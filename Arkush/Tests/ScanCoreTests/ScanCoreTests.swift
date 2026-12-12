import XCTest
import CoreGraphics
@testable import ScanCore

final class ScanCoreTests: XCTestCase {
    func testMaskDragClampsAndRejectsTinySelections() {
        let box = UnitBox.drag(from: CGPoint(x: -10,y: 25),to: CGPoint(x: 150,y: 75),size: CGSize(width: 100,height: 100))
        XCTAssertEqual(box, UnitBox(x: 0,y: 0.25,width: 1,height: 0.5))
        XCTAssertNil(UnitBox.drag(from: .zero,to: .zero,size: CGSize(width: 100,height: 100)))
        XCTAssertFalse(UnitBox(x: .nan,y: 0,width: 1,height: 1).isValid)
    }
    func testMaskRotationKeepsEdgeSelectionsValid() {
        let original = UnitBox(x: 0.2,y: 0.2,width: 0.8,height: 0.8)
        var box = original
        for _ in 0..<4 { box = box.rotatedClockwise; XCTAssertTrue(box.isValid) }
        XCTAssertEqual(box.x,original.x,accuracy: 1e-12)
        XCTAssertEqual(box.y,original.y,accuracy: 1e-12)
        XCTAssertEqual(box.width,original.width,accuracy: 1e-12)
        let right = UnitBox(x: 0.1,y: 0.2,width: 0.3,height: 0.4).rotatedClockwise
        XCTAssertEqual(right.x,0.4,accuracy: 1e-12); XCTAssertEqual(right.y,0.1,accuracy: 1e-12)
        XCTAssertEqual(right.width,0.4,accuracy: 1e-12); XCTAssertEqual(right.height,0.3,accuracy: 1e-12)
    }
    func testLegacyIndexWithoutRevisionRemainsReadable() throws {
        let json = "[{\"id\":\"00000000-0000-0000-0000-000000000001\",\"title\":\"Legacy sample\",\"createdAt\":0,\"pages\":1,\"mode\":\"document\",\"bytes\":100}]"
        let scans = try JSONDecoder().decode([SavedScan].self,from: Data(json.utf8))
        try ScanLimits.validate(scans)
        XCTAssertNil(scans[0].revision)
        XCTAssertEqual(scans[0].fileName,"00000000-0000-0000-0000-000000000001.pdf")
    }
    func testProjectRejectsUnsafeMasksAndDuplicateScans() throws {
        let record = PageRecord(id: UUID(),contentID: UUID(),turns: 0,filter: .original,adjustments: .identity,redactions: [],fillsA4: false,ocr: nil)
        var project = StoredProject(mode: .document,arrangement: .vertical,scale: .actual,options: ExportOptions(),pages: [record])
        try project.validate()
        let decoded = try JSONDecoder().decode(StoredProject.self,from: JSONEncoder().encode(project))
        try decoded.validate()
        project.pages.append(record); XCTAssertThrowsError(try project.validate())
        project.pages = [record]; project.pages[0].redactions = [UnitBox(x: -1,y: 0,width: 1,height: 1)]
        XCTAssertThrowsError(try project.validate())
    }
    func testBookletPairsPreserveEveryScanAndHandleOddCounts() {
        XCTAssertEqual(PaperLayout.scanGroups(count: 5, mode: .booklet), [[0, 1], [2, 3], [4]])
        XCTAssertEqual(PaperLayout.scanGroups(count: 0, mode: .booklet), [])
        for count in 1...ScanMode.booklet.maximumScans {
            let groups = PaperLayout.scanGroups(count: count, mode: .booklet)
            XCTAssertEqual(groups.flatMap { $0 }, Array(0..<count))
            XCTAssertEqual(groups.count, (count + 1) / 2)
            XCTAssertTrue(groups.dropLast().allSatisfy { $0.count == 2 })
        }
        XCTAssertEqual(PaperLayout.scanGroups(count: 3, mode: .document), [[0], [1], [2]])
        XCTAssertEqual(PaperLayout.scanGroups(count: 2, mode: .card), [[0, 1]])
    }
    func testBookletFramesFitA4AndKeepImagesUndistorted() {
        let bounds = CGRect(origin: .zero, size: PaperLayout.a4)
        let frames = PaperLayout.bookletFrames
        XCTAssertEqual(frames.count, 2)
        XCTAssertFalse(frames[0].intersects(frames[1]))
        XCTAssertLessThan(frames[0].maxY, frames[1].minY)
        for frame in frames {
            XCTAssertTrue(bounds.contains(frame))
            for size in [CGSize(width: 1000, height: 660), CGSize(width: 660, height: 1000)] {
                let image = PaperLayout.fit(size, inside: frame)
                XCTAssertTrue(frame.insetBy(dx: -0.001, dy: -0.001).contains(image))
                XCTAssertEqual(image.width / image.height, size.width / size.height, accuracy: 1e-9)
            }
        }
    }
    func testBookletMaximumProducesValidLibraryRecord() throws {
        let count = ScanMode.booklet.outputPages(for: ScanMode.booklet.maximumScans)
        XCTAssertEqual(count, 20)
        let record = SavedScan(id: UUID(), title: "Synthetic booklet", createdAt: Date(), pages: count, mode: .booklet, bytes: 100)
        try ScanLimits.validate([record])
        XCTAssertEqual(try JSONDecoder().decode(SavedScan.self, from: JSONEncoder().encode(record)), record)
        XCTAssertEqual(ScanMode.document.maximumScans, 20)
        XCTAssertEqual(ScanMode.card.maximumScans, 2)
    }
    func testToneControlsRejectNonFiniteAndOutOfRangeValues() {
        let invalid = ToneAdjustments(exposure: .nan, brightness: .infinity, contrast: -100, highlights: 20, shadows: -1).normalized
        XCTAssertEqual(invalid.exposure, 0)
        XCTAssertEqual(invalid.brightness, 0)
        XCTAssertEqual(invalid.contrast, 0.5)
        XCTAssertEqual(invalid.highlights, 1)
        XCTAssertEqual(invalid.shadows, 0)
        XCTAssertEqual(ToneAdjustments.reducedGlare.normalized, .reducedGlare)
        XCTAssertEqual(ToneAdjustments.identity.normalized, .identity)
    }
    func testA4AndActualCardDimensions() {
        XCTAssertEqual(PaperLayout.a4.width / PaperLayout.pointsPerMM, 210, accuracy: 1e-9)
        XCTAssertEqual(PaperLayout.a4.height / PaperLayout.pointsPerMM, 297, accuracy: 1e-9)
        for arrangement in CardArrangement.allCases {
            let frames = PaperLayout.cardFrames(arrangement: arrangement, scale: .actual)
            XCTAssertEqual(frames.count, 2)
            for frame in frames {
                XCTAssertEqual(frame.width / PaperLayout.pointsPerMM, 85.6, accuracy: 1e-9)
                XCTAssertEqual(frame.height / PaperLayout.pointsPerMM, 53.98, accuracy: 1e-9)
            }
        }
    }
    func testEveryLayoutFitsA4WithoutOverlap() {
        let paper = CGRect(origin: .zero, size: PaperLayout.a4)
        for arrangement in CardArrangement.allCases { for scale in CardScale.allCases {
            let frames = PaperLayout.cardFrames(arrangement: arrangement, scale: scale)
            XCTAssertTrue(frames.allSatisfy { paper.contains($0) })
            XCTAssertFalse(frames[0].intersects(frames[1]))
            XCTAssertEqual(frames[0].width / frames[0].height, PaperLayout.card.width / PaperLayout.card.height, accuracy: 1e-9)
        } }
    }
    func testFitPreservesImageRatioAndCentersImage() {
        let bounds = CGRect(x: 20, y: 50, width: 200, height: 100)
        let result = PaperLayout.fit(CGSize(width: 300, height: 300), inside: bounds)
        XCTAssertEqual(result, CGRect(x: 70, y: 50, width: 100, height: 100))
        XCTAssertEqual(PaperLayout.fit(.zero, inside: bounds), .zero)
    }
    func testCropRejectsCrossedAndCollapsedCorners() {
        let valid = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)]
        XCTAssertTrue(CropGeometry.isValid(valid))
        XCTAssertFalse(CropGeometry.isValid([valid[0], valid[2], valid[1], valid[3]]))
        XCTAssertFalse(CropGeometry.isValid(Array(repeating: .zero, count: 4)))
        XCTAssertFalse(CropGeometry.isValid([]))
    }
    func testLibraryRoundTripAndSafeFileNames() throws {
        let record = SavedScan(id: UUID(), title: "Документ / особистий", createdAt: Date(timeIntervalSince1970: 500), pages: 2, mode: .document, bytes: 100)
        try ScanLimits.validate([record])
        XCTAssertEqual(try JSONDecoder().decode([SavedScan].self, from: JSONEncoder().encode([record])), [record])
        XCTAssertFalse(record.fileName.contains("/"))
        XCTAssertThrowsError(try ScanLimits.validate([record, record]))
    }
    func testLibraryRejectsInvalidMetadata() {
        for pages in [0, 21] {
            let record = SavedScan(id: UUID(), title: "Test", createdAt: Date(), pages: pages, mode: .document, bytes: 100)
            XCTAssertThrowsError(try ScanLimits.validate([record]))
        }
        XCTAssertThrowsError(try ScanLimits.validate([SavedScan(id: UUID(), title: " ", createdAt: Date(), pages: 1, mode: .card, bytes: 100)]))
    }
}
