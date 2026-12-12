import Foundation
import PDFKit
import UIKit

extension ScanLibrary {
    @discardableResult
    func save(draft: ScanDraft, data: Data, asCopy: Bool = false) throws -> SavedScan {
        guard ready, let pdf = PDFDocument(data: data), pdf.pageCount > 0 else { throw ScanFailure.message("Не вдалося зберегти документ.") }
        let original = asCopy ? nil : scans.first { $0.id == draft.editingScanID }
        if draft.editingScanID != nil && !asCopy && original == nil { throw ScanFailure.message("Початковий документ уже видалено. Збережіть окрему копію.") }
        let id = original?.id ?? UUID(), revision = UUID()
        let directory = folder.appendingPathComponent("projects/\(id.uuidString)/\(revision.uuidString)", isDirectory: true)
        let project = StoredProject(mode: draft.mode, arrangement: draft.arrangement, scale: draft.scale,
                                    options: draft.options, pages: draft.pages.map(\.record))
        try project.validate()
        let trimmed = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "Скан " + Date().formatted(date: .numeric, time: .shortened) : trimmed
        let result = SavedScan(id: id, title: title, createdAt: original?.createdAt ?? Date(), pages: pdf.pageCount,
                               mode: draft.mode, bytes: data.count, revision: revision)
        try ScanLimits.validate([result])
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        do {
            for page in draft.pages {
                let target = directory.appendingPathComponent(page.record.fileName)
                try manager.copyItem(at: page.url, to: target)
                try manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
            }
            try JSONEncoder().encode(project).write(to: directory.appendingPathComponent("project.json"), options: [.atomic, .completeFileProtection])
            try data.write(to: directory.appendingPathComponent("document.pdf"), options: [.atomic, .completeFileProtection])
            var next = scans
            if let index = next.firstIndex(where: { $0.id == id }) { next[index] = result } else { next.insert(result, at: 0) }
            // The atomic index is changed only after every file in this immutable revision exists.
            // Older revisions and legacy PDFs remain intact if a write fails or the app is interrupted.
            try commit(next)
            return result
        } catch { try? manager.removeItem(at: directory); throw error }
    }
    func editableDraft(_ scan: SavedScan, asCopy: Bool = false) async throws -> ScanDraft {
        guard ready else { throw ScanFailure.message("Бібліотека недоступна.") }
        let pdfURL = url(scan), hasSources = scan.revision != nil
        let loaded = try await Task.detached(priority: .userInitiated) { try ProjectFiles.restore(pdfURL: pdfURL, hasSources: hasSources) }.value
        let project = loaded.project
        let draft = ScanDraft(mode: project.mode, restoredFolder: loaded.folder)
        draft.defaultFilter = project.mode == .document ? .cleanColor : .original
        for record in project.pages {
            var page = DraftPage(id: record.id, url: loaded.folder.appendingPathComponent(record.fileName))
            page.contentID = record.contentID; page.turns = record.turns
            page.filter = record.filter; page.adjustments = record.adjustments
            page.cleanupStrength = record.cleanupStrength ?? 0.95
            page.redactions = record.redactions; page.fillsA4 = record.fillsA4; page.ocr = record.ocr
            draft.pages.append(page)
        }
        draft.arrangement = project.arrangement; draft.scale = project.scale; draft.options = project.options
        draft.legacyImport = !hasSources
        draft.title = scan.title + (asCopy ? " · копія" : "")
        draft.editingScanID = asCopy ? nil : scan.id
        return draft
    }
}

struct LoadedProject { var project: StoredProject; var folder: URL }
enum ProjectFiles {
    static func restore(pdfURL: URL, hasSources: Bool) throws -> LoadedProject {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("scan-" + UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        do {
            let project: StoredProject
            if hasSources {
                let directory = pdfURL.deletingLastPathComponent()
                project = try JSONDecoder().decode(StoredProject.self, from: Data(contentsOf: directory.appendingPathComponent("project.json")))
                try project.validate()
                for record in project.pages { try manager.copyItem(at: directory.appendingPathComponent(record.fileName), to: folder.appendingPathComponent(record.fileName)) }
            } else {
                guard let pdf = PDFDocument(url: pdfURL), !pdf.isLocked, pdf.pageCount > 0, pdf.pageCount <= ScanLimits.pages else { throw ScanFailure.message("Не вдалося відкрити PDF для редагування.") }
                var records: [PageRecord] = []
                for number in 0..<pdf.pageCount {
                    try autoreleasepool {
                        guard let page = pdf.page(at: number) else { throw ScanFailure.message("Не вдалося прочитати сторінку PDF.") }
                        let bounds = page.bounds(for: .cropBox)
                        guard bounds.width > 0, bounds.height > 0, bounds.width.isFinite, bounds.height.isFinite else { throw ScanFailure.message("Некоректний розмір сторінки.") }
                        let factor = 3400 / max(bounds.width,bounds.height)
                        let image = page.thumbnail(of: CGSize(width: bounds.width * factor,height: bounds.height * factor), for: .cropBox)
                        guard let bytes = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.96) else { throw ScanFailure.message("Не вдалося відкрити сторінку.") }
                        let record = PageRecord(id: UUID(),contentID: UUID(),turns: 0,filter: .original,adjustments: .identity,redactions: [],fillsA4: true,ocr: nil)
                        try bytes.write(to: folder.appendingPathComponent(record.fileName), options: [.atomic,.completeFileProtection]); records.append(record)
                    }
                }
                project = StoredProject(mode: .document,arrangement: .vertical,scale: .actual,options: ExportOptions(quality: .print),pages: records)
            }
            return LoadedProject(project: project,folder: folder)
        } catch { try? manager.removeItem(at: folder); throw error }
    }
}
