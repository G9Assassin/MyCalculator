import XCTest
import CoreGraphics
@testable import ScanCore

final class ScanCoreTests: XCTestCase {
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
