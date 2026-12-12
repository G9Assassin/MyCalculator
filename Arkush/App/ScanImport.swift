import UIKit
import ImageIO

// Stage one decoded image at a time on disk; a 40-scan import must not retain 40 full-resolution bitmaps.
final class ScanImport {
    let folder: URL
    private(set) var pages: [DraftPage] = []
    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("scan-" + UUID().uuidString,isDirectory: true)
        try FileManager.default.createDirectory(at: folder,withIntermediateDirectories: true,attributes: [.protectionKey: FileProtectionType.complete])
    }
    deinit { cleanup() }
    func cleanup() { try? FileManager.default.removeItem(at: folder) }
    func append(data: Data) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways: true,
                 kCGImageSourceThumbnailMaxPixelSize: 4000,kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else {
            throw ScanFailure.message("Не вдалося прочитати фото.")
        }
        try append(UIImage(cgImage: image))
    }
    func append(_ image: UIImage) throws {
        let id = UUID(), target = folder.appendingPathComponent(UUID().uuidString + ".jpg")
        guard let data = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.96) else { throw ScanFailure.message("Не вдалося підготувати скан.") }
        try data.write(to: target,options: [.atomic,.completeFileProtection]); pages.append(DraftPage(id: id,url: target))
    }
}

extension ScanDraft {
    func adopt(_ batch: ScanImport, replacing index: Int? = nil) throws {
        guard !batch.pages.isEmpty else { return }
        if let index {
            guard pages.indices.contains(index), batch.pages.count == 1, pages[index].redactions.isEmpty else {
                throw ScanFailure.message("Перед заміною скиньте закриті ділянки та оберіть один скан.")
            }
        }
        guard index != nil || pages.count + batch.pages.count <= mode.maximumScans else { throw ScanFailure.message("Перевищено кількість сканів у документі.") }
        var prepared: [DraftPage] = []
        do {
            for source in batch.pages {
                var page = source; page.url = folder.appendingPathComponent(UUID().uuidString + ".jpg")
                page.filter = defaultFilter
                try FileManager.default.copyItem(at: source.url,to: page.url); prepared.append(page)
                if let profile = incomingProfile { prepared[prepared.count - 1].filter = profile.filter; prepared[prepared.count - 1].adjustments = profile.adjustments.normalized; prepared[prepared.count - 1].cleanupStrength = profile.cleanupStrength ?? 0.95 }
            }
        } catch { for page in prepared { try? FileManager.default.removeItem(at: page.url) }; throw error }
        if let index, let page = prepared.first { pages[index] = page } else { pages.append(contentsOf: prepared) }
    }
}
