import UIKit
import PDFKit

enum PDFService {
    static func create(pages: [DraftPage], mode: ScanMode, arrangement: CardArrangement, scale: CardScale, title: String) throws -> Data {
        guard !pages.isEmpty, pages.count <= ScanLimits.pages, mode != .card || pages.count == 2 else {
            throw ScanFailure.message("Додайте всі потрібні сторінки.")
        }
        let bounds = CGRect(origin: .zero, size: PaperLayout.a4)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Arkush"]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        var unreadable = false
        let data = renderer.pdfData { context in
            if mode == .card {
                context.beginPage(); UIColor.white.setFill(); context.fill(bounds)
                let frames = PaperLayout.cardFrames(arrangement: arrangement, scale: scale)
                for (page, frame) in zip(pages, frames) {
                    autoreleasepool {
                        guard let image = page.image() else { unreadable = true; return }
                        image.draw(in: PaperLayout.fit(image.size, inside: frame))
                    }
                }
            } else {
                for page in pages {
                    autoreleasepool {
                        guard let image = page.image() else { unreadable = true; return }
                        context.beginPage(); UIColor.white.setFill(); context.fill(bounds)
                        image.draw(in: PaperLayout.fit(image.size, inside: bounds.insetBy(dx: 18, dy: 18)))
                    }
                }
            }
        }
        guard !unreadable, let document = PDFDocument(data: data), document.pageCount == (mode == .card ? 1 : pages.count) else {
            throw ScanFailure.message("Не вдалося сформувати PDF. Спробуйте перезняти сторінку.")
        }
        return data
    }
    static func importPDF(_ url: URL, available: Int) throws -> [UIImage] {
        let info = try url.resourceValues(forKeys: [.fileSizeKey])
        guard (info.fileSize ?? Int.max) <= ScanLimits.importBytes else { throw ScanFailure.message("Оберіть PDF розміром до 50 МБ.") }
        guard let pdf = PDFDocument(url: url), !pdf.isLocked else { throw ScanFailure.message("Не вдалося відкрити PDF. Можливо, він захищений паролем.") }
        guard pdf.pageCount > 0, pdf.pageCount <= available else { throw ScanFailure.message("Забагато сторінок. У документі може бути до 20 сторінок.") }
        // Imported PDFs become new scan images; the source file is never changed.
        return try (0..<pdf.pageCount).map { index in
            guard let page = pdf.page(at: index) else { throw ScanFailure.message("Не вдалося прочитати сторінку PDF.") }
            let rect = page.bounds(for: .cropBox)
            guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else { throw ScanFailure.message("Некоректний розмір сторінки.") }
            let factor = 2200 / max(rect.width, rect.height)
            return page.thumbnail(of: CGSize(width: rect.width * factor, height: rect.height * factor), for: .cropBox)
        }
    }
}

@MainActor
final class ScanLibrary: ObservableObject {
    @Published private(set) var scans: [SavedScan] = []
    @Published var error: String?
    private(set) var folder: URL
    private var ready = true
    init(snapshot: Bool = false) {
        let base = snapshot ? FileManager.default.temporaryDirectory : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent(snapshot ? "Arkush-preview-" + UUID().uuidString : "Arkush-library", isDirectory: true)
        do {
            if !snapshot {
                let temporary = FileManager.default.temporaryDirectory
                for item in (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? [] {
                    let name = item.lastPathComponent
                    if let prefix = ["scan-", "export-"].first(where: { name.hasPrefix($0) }), UUID(uuidString: String(name.dropFirst(prefix.count))) != nil {
                        try? FileManager.default.removeItem(at: item)
                    }
                }
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var excluded = folder; var values = URLResourceValues(); values.isExcludedFromBackup = true; try excluded.setResourceValues(values)
            let index = folder.appendingPathComponent("index.json")
            if FileManager.default.fileExists(atPath: index.path) {
                scans = try JSONDecoder().decode([SavedScan].self, from: Data(contentsOf: index)); try ScanLimits.validate(scans)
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
        let previous = scans
        try commit(scans.filter { $0.id != scan.id })
        do { if FileManager.default.fileExists(atPath: url(scan).path) { try FileManager.default.removeItem(at: url(scan)) } }
        catch { try? commit(previous); throw error }
    }
    private func commit(_ next: [SavedScan]) throws {
        guard ready else { throw ScanFailure.message("Бібліотека зараз недоступна.") }
        try ScanLimits.validate(next)
        let data = try JSONEncoder().encode(next)
        try data.write(to: folder.appendingPathComponent("index.json"), options: [.atomic, .completeFileProtection]); scans = next
    }
}
