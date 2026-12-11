import XCTest
import CoreGraphics
@testable import ScanCore

final class ScanCoreTests: XCTestCase {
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
