import XCTest
import UIKit
import PDFKit
@testable import Arkush

final class PaperTests: XCTestCase {
    private func rgb(_ image: UIImage, x: Int,y: Int,width: Int = 20,height: Int = 10) throws -> [Double] {
        let cg = try XCTUnwrap(image.cgImage?.cropping(to: CGRect(x: x,y: y,width: width,height: height)))
        var bytes = [UInt8](repeating: 0,count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress,width: width,height: height,bitsPerComponent: 8,bytesPerRow: width * 4,space: CGColorSpaceCreateDeviceRGB(),bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(cg,in: CGRect(x: 0,y: 0,width: width,height: height))
        }
        return (0..<3).map { component in stride(from: component,to: bytes.count,by: 4).map { Double(bytes[$0]) }.reduce(0,+) / Double(width * height) }
    }
    @MainActor func testPaperCleaningRemovesUnevenBackgroundAndPreservesInk() throws {
        let original = DemoScans.shadowChart()
        let clean = ImageProcessing.render(original,turns: 0,filter: .cleanColor)
        let before = try [100,500,880].map { try rgb(original,x: $0,y: 600).reduce(0,+) / 3 }
        let after = try [100,500,880].map { try rgb(clean,x: $0,y: 600).reduce(0,+) / 3 }
        XCTAssertGreaterThan(before.max()! - before.min()!,50)
        XCTAssertLessThan(after.max()! - after.min()!,20)
        XCTAssertGreaterThan(after.min()!,230)
        XCTAssertLessThan(try rgb(clean,x: 100,y: 104,width: 20,height: 5).max()!,35)
        XCTAssertLessThan(try rgb(clean,x: 100,y: 150,width: 20,height: 2).reduce(0,+) / 3,205)
        let blue = try rgb(clean,x: 840,y: 108,width: 30,height: 8)
        XCTAssertGreaterThan(blue[2] - blue[0],60)
        let surroundingPaper = try rgb(clean,x: 840,y: 90,width: 30,height: 5)
        XCTAssertLessThan(surroundingPaper.max()! - surroundingPaper.min()!,8,"A colored halo appeared around blue ink")
        let restored = ImageProcessing.render(original,turns: 0,filter: .cleanColor,cleanupStrength: 0)
        XCTAssertEqual(restored.pngData(),ImageProcessing.render(original,turns: 0,filter: .original).pngData())
    }
    @MainActor func testPageMoveRetainsEverySettingAndPersistsWithSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("test-order-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ScanLibrary(testFolder: root), draft = ScanDraft(mode: .booklet); defer { draft.cleanup() }
        try draft.add((1...5).map { DemoScans.booklet(number: $0) })
        let id = draft.pages[0].id, bytes = try Data(contentsOf: draft.pages[0].url)
        draft.pages[0].filter = .cleanGray; draft.pages[0].cleanupStrength = 0.65
        draft.pages[0].turns = 1; draft.pages[0].redactions = [UnitBox(x: 0.1,y: 0.2,width: 0.3,height: 0.2)]
        let before = draft.exportFingerprint
        XCTAssertTrue(draft.move(pageID: id,to: 4)); XCTAssertNotEqual(before,draft.exportFingerprint)
        XCTAssertEqual(draft.pages.last?.id,id); XCTAssertEqual(draft.pages.last?.turns,1); XCTAssertEqual(draft.pages.last?.redactions.count,1)
        let record = try library.save(draft: draft,data: try await draft.renderPDF())
        let restored = try await library.editableDraft(record); defer { restored.cleanup() }
        XCTAssertEqual(restored.pages.last?.id,id); XCTAssertEqual(restored.pages.last?.filter,.cleanGray)
        XCTAssertEqual(restored.pages.last?.cleanupStrength,0.65); XCTAssertEqual(try Data(contentsOf: restored.pages.last!.url),bytes)
        XCTAssertEqual(record.pages,3)
    }
    @MainActor func testPDFUsesPerPageOrientationAndKeepsCardAndBookletPortrait() async throws {
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([DemoScans.shadowChart(),DemoScans.document(number: 1)])
        let data = try await draft.renderPDF()
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount,2)
        XCTAssertGreaterThan(pdf.page(at: 0)!.bounds(for: .mediaBox).width,pdf.page(at: 0)!.bounds(for: .mediaBox).height)
        XCTAssertLessThan(pdf.page(at: 1)!.bounds(for: .mediaBox).width,pdf.page(at: 1)!.bounds(for: .mediaBox).height)
        draft.options.paperOrientation = .portrait
        let fixedData = try await draft.renderPDF()
        let fixed = try XCTUnwrap(PDFDocument(data: fixedData))
        XCTAssertLessThan(fixed.page(at: 0)!.bounds(for: .mediaBox).width,fixed.page(at: 0)!.bounds(for: .mediaBox).height)
        for mode in [ScanMode.card,.booklet] {
            let pages = ScanDraft(mode: mode); defer { pages.cleanup() }; try pages.add([DemoScans.shadowChart(),DemoScans.shadowChart()]); pages.options.paperOrientation = .landscape
            let outputData = try await pages.renderPDF()
            let output = try XCTUnwrap(PDFDocument(data: outputData))
            XCTAssertEqual(output.pageCount,1); XCTAssertLessThan(output.page(at: 0)!.bounds(for: .mediaBox).width,output.page(at: 0)!.bounds(for: .mediaBox).height)
        }
    }
}
