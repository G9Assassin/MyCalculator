import UIKit
import PDFKit

enum PDFService {
    static func create(pages: [DraftPage], mode: ScanMode, arrangement: CardArrangement, scale: CardScale, title: String, options: ExportOptions = ExportOptions()) throws -> Data {
        guard !pages.isEmpty, pages.count <= mode.maximumScans, mode != .card || pages.count == 2 else {
            throw ScanFailure.message("Додайте всі потрібні сторінки.")
        }
        let bounds = CGRect(origin: .zero, size: PaperLayout.a4)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Arkush"]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        var unreadable = false
        var processingError: Error?
        let data = renderer.pdfData { context in
            let groups = PaperLayout.scanGroups(count: pages.count, mode: mode)
            for group in groups {
                let paper = mode == .document ? PaperLayout.documentSize(image: pages[group[0]].displaySize,orientation: options.paperOrientation ?? .portrait) : PaperLayout.a4
                let pageBounds = CGRect(origin: .zero,size: paper)
                let frames = mode == .card ? PaperLayout.cardFrames(arrangement: arrangement, scale: scale)
                    : (mode == .booklet ? PaperLayout.bookletFrames : [pageBounds.insetBy(dx: 18, dy: 18)])
                context.beginPage(withBounds: pageBounds,pageInfo: [:]); UIColor.white.setFill(); context.fill(pageBounds)
                for (index, frame) in zip(group, frames) {
                    autoreleasepool {
                        guard let source = pages[index].image(limit: options.quality.maximumPixels) else { unreadable = true; return }
                        let marked = ImageProcessing.privacy(source, boxes: [], watermark: options.watermark)
                        guard let bytes = marked.jpegData(compressionQuality: options.quality.jpegQuality), let image = UIImage(data: bytes) else { unreadable = true; return }
                        let destination = mode == .document && pages[index].fillsA4 ? pageBounds : frame
                        let imageRect = PaperLayout.fit(image.size, inside: destination)
                        image.draw(in: imageRect)
                        if options.searchable {
                            do {
                                // Recognize ONLY the flattened, masked image, never the stored original or an old OCR cache.
                                let spans = try OCRService.recognize(image)
                                OCRService.drawInvisible(spans, imageRect: imageRect, context: context.cgContext)
                            } catch { processingError = error }
                        }
                    }
                }
            }
        }
        if let processingError { throw processingError }
        guard !unreadable, let document = PDFDocument(data: data), document.pageCount == mode.outputPages(for: pages.count) else {
            throw ScanFailure.message("Не вдалося сформувати PDF. Спробуйте перезняти сторінку.")
        }
        return data
    }
    static func importPDF(_ url: URL, available: Int) throws -> ScanImport {
        let info = try url.resourceValues(forKeys: [.fileSizeKey])
        guard (info.fileSize ?? Int.max) <= ScanLimits.importBytes else { throw ScanFailure.message("Оберіть PDF розміром до 50 МБ.") }
        guard let pdf = PDFDocument(url: url), !pdf.isLocked else { throw ScanFailure.message("Не вдалося відкрити PDF. Можливо, він захищений паролем.") }
        guard pdf.pageCount > 0, pdf.pageCount <= available else { throw ScanFailure.message("У цьому документі можна додати ще \(available) сканів.") }
        // Imported PDFs become new scan images; the source file is never changed.
        let batch = try ScanImport()
        for index in 0..<pdf.pageCount { try autoreleasepool {
            guard let page = pdf.page(at: index) else { throw ScanFailure.message("Не вдалося прочитати сторінку PDF.") }
            let rect = page.bounds(for: .cropBox)
            guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else { throw ScanFailure.message("Некоректний розмір сторінки.") }
            let factor = 3400 / max(rect.width, rect.height)
            try batch.append(page.thumbnail(of: CGSize(width: rect.width * factor, height: rect.height * factor), for: .cropBox))
        } }
        return batch
    }
}

@MainActor
final class ScanLibrary: ObservableObject {
    @Published private(set) var scans: [SavedScan] = []
    @Published var error: String?
    @Published private(set) var profiles: [ToneProfile] = []
    private(set) var folder: URL
    private(set) var ready = true
    init(snapshot: Bool = false, testFolder: URL? = nil) {
        let base = snapshot ? FileManager.default.temporaryDirectory : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = testFolder ?? base.appendingPathComponent(snapshot ? "Arkush-preview-" + UUID().uuidString : "Arkush-library", isDirectory: true)
        do {
            if !snapshot && testFolder == nil {
                let temporary = FileManager.default.temporaryDirectory
                for item in (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? [] {
                    let name = item.lastPathComponent
                    if let prefix = ["scan-", "export-", "trash-"].first(where: { name.hasPrefix($0) }), UUID(uuidString: String(name.dropFirst(prefix.count))) != nil {
                        try? FileManager.default.removeItem(at: item)
                    }
                }
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var excluded = folder; var values = URLResourceValues(); values.isExcludedFromBackup = true; try excluded.setResourceValues(values)
            let index = folder.appendingPathComponent("index.json")
            if FileManager.default.fileExists(atPath: index.path) {
                scans = try JSONDecoder().decode([SavedScan].self, from: Data(contentsOf: index)); try ScanLimits.validate(scans)
                removeDeletedFiles()
            }
            let presets = folder.appendingPathComponent("profiles.json")
            if FileManager.default.fileExists(atPath: presets.path) {
                profiles = (try? JSONDecoder().decode([ToneProfile].self, from: Data(contentsOf: presets))) ?? []
                profiles = profiles.filter { !$0.title.isEmpty && $0.title.count <= 60 && $0.adjustments == $0.adjustments.normalized && ($0.cleanupStrength.map({ $0.isFinite && (0...1).contains($0) }) ?? true) }
            }
        } catch { ready = false; self.error = "Не вдалося відкрити бібліотеку. Файли залишено без змін. \(error.localizedDescription)" }
    }
    func url(_ scan: SavedScan) -> URL { folder.appendingPathComponent(scan.fileName) }
    @discardableResult func save(data: Data, title: String, mode: ScanMode) throws -> SavedScan {
        guard ready, let pdf = PDFDocument(data: data), pdf.pageCount > 0 else { throw ScanFailure.message("Не вдалося зберегти PDF.") }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let scan = SavedScan(id: UUID(), title: trimmed.isEmpty ? "Скан " + Date().formatted(date: .numeric, time: .shortened) : trimmed,
                            createdAt: Date(), pages: pdf.pageCount, mode: mode, bytes: data.count)
        let target = url(scan)
        try data.write(to: target, options: [.atomic, .completeFileProtection])
        do { try commit([scan] + scans) } catch { try? FileManager.default.removeItem(at: target); throw error }
        return scan
    }
    func rename(_ scan: SavedScan, to name: String) throws {
        var next = scans
        guard let index = next.firstIndex(where: { $0.id == scan.id }) else { return }
        next[index].title = name.trimmingCharacters(in: .whitespacesAndNewlines); try commit(next)
    }
    func delete(_ scan: SavedScan) throws {
        // Commit first: an interrupted deletion must never leave a live index pointing at missing files.
        // Unreferenced files are removed now and retried after a successfully decoded index at startup.
        try commit(scans.filter { $0.id != scan.id })
        removeDeletedFiles()
    }
    private func removeDeletedFiles() {
        let manager = FileManager.default, retained = Set(scans.map(\.id))
        for item in (try? manager.contentsOfDirectory(at: folder,includingPropertiesForKeys: nil)) ?? [] where item.pathExtension == "pdf" {
            if let id = UUID(uuidString: item.deletingPathExtension().lastPathComponent), !retained.contains(id) { try? manager.removeItem(at: item) }
        }
        let projects = folder.appendingPathComponent("projects",isDirectory: true)
        for item in (try? manager.contentsOfDirectory(at: projects,includingPropertiesForKeys: nil)) ?? [] {
            if let id = UUID(uuidString: item.lastPathComponent), !retained.contains(id) { try? manager.removeItem(at: item) }
        }
    }
    func commit(_ next: [SavedScan]) throws {
        guard ready else { throw ScanFailure.message("Бібліотека зараз недоступна.") }
        try ScanLimits.validate(next)
        let data = try JSONEncoder().encode(next)
        try data.write(to: folder.appendingPathComponent("index.json"), options: [.atomic, .completeFileProtection]); scans = next
    }
    func saveProfile(_ profile: ToneProfile) throws {
        let name = profile.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 60, profiles.count < 30, profile.cleanupStrength.map({ $0.isFinite && (0...1).contains($0) }) ?? true else { throw ScanFailure.message("Назва профілю: 1–60 символів. Можна зберегти до 30 профілів. Перевірте параметри очищення.") }
        var value = profile; value.title = name; value.adjustments = value.adjustments.normalized
        let next = profiles + [value]
        try JSONEncoder().encode(next).write(to: folder.appendingPathComponent("profiles.json"), options: [.atomic, .completeFileProtection]); profiles = next
    }
    func deleteProfile(_ id: UUID) throws {
        let next = profiles.filter { $0.id != id }
        try JSONEncoder().encode(next).write(to: folder.appendingPathComponent("profiles.json"), options: [.atomic, .completeFileProtection]); profiles = next
    }
}
