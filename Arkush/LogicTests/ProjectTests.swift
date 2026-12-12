import XCTest
import UIKit
import PDFKit
@testable import Arkush

final class ProjectTests: XCTestCase {
    @MainActor private func makeLibrary() throws -> (ScanLibrary, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("test-library-" + UUID().uuidString)
        return (ScanLibrary(testFolder: folder),folder)
    }
    @MainActor func testEditableRevisionsRetainSourcesAndReplaceOnlyAfterSave() async throws {
        let (library,root) = try makeLibrary(); defer { try? FileManager.default.removeItem(at: root) }
        let draft = ScanDraft(mode: .booklet); defer { draft.cleanup() }
        try draft.add((1...3).map { DemoScans.booklet(number: $0) })
        draft.title = "Editable sample"; draft.pages[0].adjustments.exposure = -0.7
        draft.pages[1].redactions = [UnitBox(x: 0.1,y: 0.2,width: 0.2,height: 0.15)]
        let data = try await draft.renderPDF()
        let original = try library.save(draft: draft,data: data)
        let originalURL = library.url(original)
        XCTAssertNotNil(original.revision); XCTAssertEqual(original.pages,2)
        let reopenedLibrary = ScanLibrary(testFolder: root)
        let reopened = try await reopenedLibrary.editableDraft(reopenedLibrary.scans[0]); defer { reopened.cleanup() }
        XCTAssertEqual(reopened.mode,.booklet); XCTAssertEqual(reopened.pages.count,3)
        XCTAssertEqual(reopened.pages[0].adjustments.exposure,-0.7)
        XCTAssertEqual(reopened.pages[1].redactions,draft.pages[1].redactions)
        XCTAssertEqual(try Data(contentsOf: reopened.pages[0].url),try Data(contentsOf: draft.pages[0].url))
        try reopened.add([DemoScans.booklet(number: 4),DemoScans.booklet(number: 5)])
        let nextData = try await reopened.renderPDF()
        let updated = try reopenedLibrary.save(draft: reopened,data: nextData)
        XCTAssertEqual(updated.id,original.id); XCTAssertEqual(updated.createdAt,original.createdAt)
        XCTAssertNotEqual(updated.revision,original.revision); XCTAssertEqual(updated.pages,3)
        XCTAssertEqual(reopenedLibrary.scans.count,1)
        XCTAssertEqual(try Data(contentsOf: originalURL),data)
        XCTAssertEqual(try PDFDocument(data: Data(contentsOf: reopenedLibrary.url(updated)))?.pageCount,3)
    }
    @MainActor func testFailedSourceCopyLeavesPreviousPDFAndIndexIntact() async throws {
        let (library,root) = try makeLibrary(); defer { try? FileManager.default.removeItem(at: root) }
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([DemoScans.document(number: 1)])
        let data = try await draft.renderPDF(), original = try library.save(draft: draft,data: data)
        draft.editingScanID = original.id
        draft.pages[0].url = draft.folder.appendingPathComponent("missing.jpg")
        XCTAssertThrowsError(try library.save(draft: draft,data: data))
        XCTAssertEqual(library.scans,[original])
        XCTAssertEqual(try Data(contentsOf: library.url(original)),data)
        XCTAssertEqual(ScanLibrary(testFolder: root).scans,[original])
    }
    @MainActor func testLegacyBookletOpensAsExistingA4PagesWithoutRePairing() async throws {
        let (library,root) = try makeLibrary(); defer { try? FileManager.default.removeItem(at: root) }
        let book = ScanDraft(mode: .booklet); defer { book.cleanup() }
        try book.add((1...3).map { DemoScans.booklet(number: $0) })
        let data = try await book.renderPDF()
        let legacy = try library.save(data: data,title: "Legacy booklet",mode: .booklet)
        let edit = try await library.editableDraft(legacy); defer { edit.cleanup() }
        XCTAssertTrue(edit.legacyImport); XCTAssertEqual(edit.mode,.document)
        XCTAssertEqual(edit.pages.count,2); XCTAssertTrue(edit.pages.allSatisfy(\.fillsA4))
        let updatedData = try await edit.renderPDF()
        XCTAssertEqual(PDFDocument(data: updatedData)?.pageCount,2)
        _ = try library.save(draft: edit,data: updatedData)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent(legacy.id.uuidString + ".pdf")),data)
    }
    @MainActor func testBatchProfilesPersistAndDoNotCopyMasksOrRotation() async throws {
        let (library,root) = try makeLibrary(); defer { try? FileManager.default.removeItem(at: root) }
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([DemoScans.document(number: 1),DemoScans.document(number: 2)])
        draft.pages[1].redactions = [UnitBox(x: 0.1,y: 0.1,width: 0.2,height: 0.2)]
        draft.pages[1].turns = 1
        let profile = ToneProfile(title: "Desk sample",filter: .gray,adjustments: .reducedGlare)
        try library.saveProfile(profile)
        XCTAssertEqual(ScanLibrary(testFolder: root).profiles,[profile])
        draft.apply(profile,includeNew: true)
        try draft.add([DemoScans.document(number: 3)])
        XCTAssertTrue(draft.pages.allSatisfy { $0.filter == .gray && $0.adjustments == .reducedGlare })
        XCTAssertEqual(draft.pages[1].redactions.count,1); XCTAssertEqual(draft.pages[1].turns,1)
        XCTAssertTrue(draft.pages[0].redactions.isEmpty && draft.pages[2].redactions.isEmpty)
        draft.rotate(at: 1); XCTAssertEqual(draft.pages[1].redactions[0].x,0.7,accuracy: 1e-9)
        XCTAssertThrowsError(try draft.setCropped(DemoScans.document(number: 1),at: 1))
    }
    @MainActor func testPrivacyExportDropsOldOCRAndBurnsMasksIntoImage() async throws {
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([DemoScans.ocrChart()]); draft.options.searchable = true
        let original = try await draft.renderPDF()
        XCTAssertTrue((PDFDocument(data: original)?.string ?? "").uppercased().contains("918273"))
        draft.pages[0].redactions = [DemoScans.secretBox]
        draft.pages[0].ocr = OCRSnapshot(fingerprint: draft.pages[0].fingerprint,spans: [OCRSpan(text: "PRIVATE TOKEN 918273",box: DemoScans.secretBox,confidence: 1)])
        draft.options.watermark = "COPY FOR TESTING"
        let privateCopy = try await draft.renderPDF()
        let text = (PDFDocument(data: privateCopy)?.string ?? "").uppercased()
        XCTAssertTrue(text.contains("PUBLIC")); XCTAssertFalse(text.contains("918273")); XCTAssertFalse(text.contains("PRIVATE TOKEN"))
        XCTAssertNotEqual(original,privateCopy)
        let safeImage = try XCTUnwrap(draft.pages[0].image(limit: 1400))
        XCTAssertNotEqual(safeImage.pngData(),draft.pages[0].unmaskedImage(limit: 1400)?.pngData())
    }
    @MainActor func testInvisiblePDFTextPreservesUkrainianCharacters() throws {
        let bounds = CGRect(origin: .zero,size: PaperLayout.a4)
        let text = "УКРАЇНСЬКИЙ ТЕКСТ: Є І Ї Ґ"
        let span = OCRSpan(text: text,box: UnitBox(x: 0.1,y: 0.2,width: 0.8,height: 0.1),confidence: 1)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage(); UIColor.white.setFill(); context.fill(bounds)
            OCRService.drawInvisible([span],imageRect: bounds,context: context.cgContext)
        }
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertTrue((pdf.string ?? "").contains(text))
        XCTAssertFalse(pdf.findString("УКРАЇНСЬКИЙ",withOptions: .caseInsensitive).isEmpty)
    }
    @MainActor func testQualityChangesSizeAndExportCacheTracksSettings() async throws {
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([DemoScans.qualityChart()])
        draft.options.quality = .compact; let compact = try await draft.renderPDF()
        let cached = try await draft.renderPDF(); XCTAssertEqual(compact,cached)
        draft.options.quality = .balanced; let balanced = try await draft.renderPDF()
        draft.options.quality = .print; let printData = try await draft.renderPDF()
        XCTAssertLessThan(compact.count,balanced.count); XCTAssertLessThan(balanced.count,printData.count)
        for data in [compact,balanced,printData] { XCTAssertEqual(PDFDocument(data: data)?.pageCount,1) }
        let oldKey = draft.cachedExport?.key
        draft.pages[0].redactions = [UnitBox(x: 0.1,y: 0.2,width: 0.3,height: 0.1)]
        XCTAssertNotEqual(oldKey,draft.exportFingerprint + "\n" + draft.title)
    }
    @MainActor func testShareCopyAndDeletionRetainOriginalAndRemoveAllCopyRevisions() async throws {
        let (library,root) = try makeLibrary(); defer { try? FileManager.default.removeItem(at: root) }
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }; try draft.add([DemoScans.ocrChart()])
        let data = try await draft.renderPDF(), original = try library.save(draft: draft,data: data)
        let copy = try await library.editableDraft(original,asCopy: true); defer { copy.cleanup() }
        copy.pages[0].redactions = [DemoScans.secretBox]
        let record = try library.save(draft: copy,data: try await copy.renderPDF())
        XCTAssertNotEqual(record.id,original.id); XCTAssertEqual(library.scans.count,2)
        copy.editingScanID = record.id; copy.options.watermark = "COPY"
        _ = try library.save(draft: copy,data: try await copy.renderPDF())
        let copyFolder = root.appendingPathComponent("projects/" + record.id.uuidString)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: copyFolder.path).count,2)
        try library.delete(record)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copyFolder.path)); XCTAssertEqual(library.scans,[original])
        XCTAssertEqual(try Data(contentsOf: library.url(original)),data)
        // Simulate interruption after committing deletion but before unlinking an old source directory.
        try FileManager.default.createDirectory(at: copyFolder,withIntermediateDirectories: true)
        XCTAssertEqual(ScanLibrary(testFolder: root).scans,[original])
        XCTAssertFalse(FileManager.default.fileExists(atPath: copyFolder.path))
    }
    @MainActor func testStagedImportsCommitAllPagesAndKeepDraftIntactOnFailure() throws {
        let source = ScanDraft(mode: .document); defer { source.cleanup() }; try source.add([DemoScans.document(number: 1)])
        let data = try PDFService.create(pages: source.pages,mode: .document,arrangement: .vertical,scale: .actual,title: "Synthetic import")
        let url = source.folder.appendingPathComponent("sample.pdf"); try data.write(to: url)
        let batch = try PDFService.importPDF(url,available: 20); defer { batch.cleanup() }
        XCTAssertEqual(batch.pages.count,1)
        let target = ScanDraft(mode: .document); defer { target.cleanup() }
        target.incomingProfile = ToneProfile(title: "Gray",filter: .gray,adjustments: .reducedGlare)
        try target.adopt(batch)
        XCTAssertEqual(target.pages.count,1); XCTAssertEqual(target.pages[0].filter,.gray)
        XCTAssertEqual(try Data(contentsOf: target.pages[0].url),try Data(contentsOf: batch.pages[0].url))
        let old = target.pages[0].id
        let next = try ScanImport(); defer { next.cleanup() }
        try next.append(DemoScans.document(number: 2)); try next.append(DemoScans.document(number: 3))
        try FileManager.default.removeItem(at: next.pages[1].url)
        XCTAssertThrowsError(try target.adopt(next)); XCTAssertEqual(target.pages.count,1); XCTAssertEqual(target.pages[0].id,old)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target.folder.path).count,1)
        XCTAssertThrowsError(try PDFService.importPDF(url,available: 0))
    }
}
