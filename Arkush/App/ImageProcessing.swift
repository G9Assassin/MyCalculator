import UIKit
import CoreImage
import Vision
import ImageIO

struct DraftPage: Identifiable {
    let id: UUID
    var url: URL
    var turns = 0
    var filter: ScanFilter = .original
    var adjustments: ToneAdjustments = .identity
    var contentID = UUID()
    var redactions: [UnitBox] = []
    var fillsA4 = false
    var ocr: OCRSnapshot?
    var fingerprint: String {
        let boxes = redactions.map { "\($0.x),\($0.y),\($0.width),\($0.height)" }.joined(separator: ";")
        let a = adjustments.normalized
        return "\(contentID)-\(turns % 4)-\(filter.rawValue)-\(a.exposure)-\(a.brightness)-\(a.contrast)-\(a.highlights)-\(a.shadows)-\(boxes)"
    }
    var record: PageRecord {
        PageRecord(id: id, contentID: contentID, turns: ((turns % 4) + 4) % 4, filter: filter,
                   adjustments: adjustments.normalized, redactions: redactions, fillsA4: fillsA4, ocr: ocr)
    }
    func image(limit: Int = 2200, applyFilter: Bool = true) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: limit, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let rendered = ImageProcessing.render(UIImage(cgImage: cg), turns: turns, filter: applyFilter ? filter : .original,
                                              adjustments: applyFilter ? adjustments : .identity)
        // Masks stay visible even while comparing tone controls with the original.
        return ImageProcessing.privacy(rendered, boxes: redactions)
    }
    func unmaskedImage(limit: Int = 2400, applyFilter: Bool = true) -> UIImage? {
        var copy = self; copy.redactions = []; return copy.image(limit: limit, applyFilter: applyFilter)
    }
}
enum ImageProcessing {
    static let context = CIContext(options: [.cacheIntermediates: false])
    static func normalize(_ image: UIImage, maximum: CGFloat = 4000) -> UIImage {
        let factor = min(1, maximum / max(image.size.width, image.size.height))
        let size = CGSize(width: max(1, image.size.width * factor), height: max(1, image.size.height * factor))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size)); image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
    static func privacy(_ image: UIImage, boxes: [UnitBox], watermark: String = "") -> UIImage {
        let valid = boxes.filter(\.isValid)
        guard !valid.isEmpty || !watermark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return image }
        let bounds = CGRect(origin: .zero, size: image.size)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { ctx in
            image.draw(in: bounds)
            UIColor.black.setFill()
            for box in valid { ctx.fill(box.rect(in: bounds).integral) }
            if !watermark.isEmpty {
                let text = String(watermark.prefix(160)) as NSString
                let font = UIFont.systemFont(ofSize: max(16, min(image.size.width, image.size.height) / 18), weight: .bold)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(red: 0.65, green: 0.1, blue: 0.1, alpha: 0.3)]
                let size = text.size(withAttributes: attributes)
                ctx.cgContext.saveGState()
                ctx.cgContext.translateBy(x: bounds.midX, y: bounds.midY)
                ctx.cgContext.rotate(by: -.pi / 8)
                let factor = min(1, image.size.width * 0.92 / max(1, size.width))
                ctx.cgContext.scaleBy(x: factor, y: factor)
                text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2), withAttributes: attributes)
                ctx.cgContext.restoreGState()
            }
        }
    }
    static func render(_ image: UIImage, turns: Int, filter: ScanFilter, adjustments: ToneAdjustments = .identity) -> UIImage {
        let count = ((turns % 4) + 4) % 4
        let size = count % 2 == 0 ? image.size : CGSize(width: image.size.height, height: image.size.width)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let rotated = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            ctx.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.rotate(by: CGFloat(count) * .pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
        let tone = adjustments.normalized
        guard filter != .original || tone != .identity, var output = CIImage(image: rotated) else { return rotated }
        let extent = output.extent
        if tone.highlights != 0 || tone.shadows != 0 {
            output = output.applyingFilter("CIHighlightShadowAdjust", parameters: ["inputHighlightAmount": 1 - tone.highlights, "inputShadowAmount": tone.shadows])
        }
        if tone.exposure != 0 { output = output.applyingFilter("CIExposureAdjust", parameters: ["inputEV": tone.exposure]) }
        output = output.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: filter == .original ? 1.0 : 0.0,
                              kCIInputContrastKey: (filter == .contrast ? 1.8 : 1.0) * tone.contrast,
                              kCIInputBrightnessKey: tone.brightness])
        guard let cg = context.createCGImage(output, from: extent) else { return rotated }
        return UIImage(cgImage: cg)
    }
    // Points use the image's top-left coordinate system, normalized to 0...1.
    static func crop(_ image: UIImage, corners: [CGPoint]) throws -> UIImage {
        guard corners.count == 4, let input = CIImage(image: image), let filter = CIFilter(name: "CIPerspectiveCorrection") else {
            throw ScanFailure.message("Не вдалося обрізати зображення.")
        }
        let points = corners.map { CGPoint(x: $0.x * input.extent.width, y: (1 - $0.y) * input.extent.height) }
        filter.setValue(input, forKey: kCIInputImageKey)
        for (key, point) in zip(["inputTopLeft", "inputTopRight", "inputBottomRight", "inputBottomLeft"], points) {
            filter.setValue(CIVector(cgPoint: point), forKey: key)
        }
        guard let output = filter.outputImage, output.extent.width > 10, output.extent.height > 10,
              output.extent.width < 10000, output.extent.height < 10000,
              let cg = context.createCGImage(output, from: output.extent) else { throw ScanFailure.message("Перевірте розташування кутів.") }
        return UIImage(cgImage: cg)
    }
    static func detect(_ image: UIImage) -> [CGPoint]? {
        guard let cg = image.cgImage else { return nil }
        let request = VNDetectRectanglesRequest(); request.maximumObservations = 1
        request.minimumConfidence = 0.6; request.minimumAspectRatio = 0.2
        request.maximumAspectRatio = 1; request.minimumSize = 0.15
        do {
            try VNImageRequestHandler(cgImage: cg).perform([request])
            guard let r = request.results?.first else { return nil }
            return [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft].map { CGPoint(x: $0.x, y: 1 - $0.y) }
        } catch { return nil }
    }
}

@MainActor
final class ScanDraft: ObservableObject, Identifiable {
    let id = UUID()
    @Published var pages: [DraftPage] = []
    @Published var title = ""
    @Published var arrangement: CardArrangement = .vertical
    @Published var scale: CardScale = .actual
    @Published var options = ExportOptions()
    @Published var incomingProfile: ToneProfile?
    var editingScanID: UUID?
    var legacyImport = false
    var sharingCopy = false
    var cachedExport: (key: String, data: Data)?
    var previewEditor = false
    var previewTool: ComposerTool?
    var previewPageTool: PageEditorTool?
    let mode: ScanMode
    let folder: URL
    init(mode: ScanMode, restoredFolder: URL? = nil) {
        self.mode = mode
        folder = restoredFolder ?? FileManager.default.temporaryDirectory.appendingPathComponent("scan-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                         attributes: [.protectionKey: FileProtectionType.complete])
    }
    func add(_ images: [UIImage], replacing index: Int? = nil) throws {
        if let index, pages.indices.contains(index), !pages[index].redactions.isEmpty {
            throw ScanFailure.message("Перед заміною скану скиньте закриті ділянки. Після заміни закрийте потрібні дані знову.")
        }
        let count = index == nil ? pages.count + images.count : pages.count
        guard count <= mode.maximumScans else { throw ScanFailure.message(mode == .card ? "Для картки потрібні дві сторони." : "У цьому режимі можна додати до \(mode.maximumScans) сканів.") }
        if index != nil, images.count != 1 { throw ScanFailure.message("Для однієї сторони залиште один знімок у вікні сканера.") }
        var added: [DraftPage] = []
        for image in images {
            let id = UUID(), url = folder.appendingPathComponent(UUID().uuidString + ".jpg")
            guard let data = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.96) else { throw ScanFailure.message("Не вдалося прочитати зображення.") }
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            var page = DraftPage(id: id, url: url)
            if let profile = incomingProfile { page.filter = profile.filter; page.adjustments = profile.adjustments }
            added.append(page)
        }
        if let index, pages.indices.contains(index), let page = added.first { pages[index] = page }
        else { pages.append(contentsOf: added) }
    }
    func setCropped(_ image: UIImage, at index: Int) throws {
        guard pages.indices.contains(index), pages[index].redactions.isEmpty else { throw ScanFailure.message("Спочатку скиньте закриті ділянки, потім обріжте скан і закрийте дані знову.") }
        guard pages.indices.contains(index), let data = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.94) else { throw ScanFailure.message("Не вдалося зберегти обрізання.") }
        let url = folder.appendingPathComponent(UUID().uuidString + ".jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection]); pages[index].url = url
        pages[index].turns = 0; pages[index].contentID = UUID(); pages[index].ocr = nil
        objectWillChange.send()
    }
    func apply(_ profile: ToneProfile, toAll: Bool = true, includeNew: Bool = false) {
        if toAll { for i in pages.indices { pages[i].filter = profile.filter; pages[i].adjustments = profile.adjustments.normalized } }
        incomingProfile = includeNew ? profile : nil
    }
    func rotate(at index: Int) {
        guard pages.indices.contains(index) else { return }
        pages[index].turns = (pages[index].turns + 1) % 4
        pages[index].redactions = pages[index].redactions.map(\.rotatedClockwise)
        pages[index].ocr = nil
    }
    var exportFingerprint: String {
        let project = StoredProject(mode: mode, arrangement: arrangement, scale: scale, options: options, pages: pages.map(\.record))
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        return (try? String(data: encoder.encode(project), encoding: .utf8)) ?? UUID().uuidString
    }
    func renderPDF() async throws -> Data {
        let key = exportFingerprint + "\n" + title
        if let cachedExport, cachedExport.key == key { return cachedExport.data }
        let items = pages, layout = mode, arrangement = arrangement, scale = scale, title = title, options = options
        let data = try await Task.detached(priority: .userInitiated) {
            try PDFService.create(pages: items, mode: layout, arrangement: arrangement, scale: scale, title: title, options: options)
        }.value
        guard key == exportFingerprint + "\n" + self.title else { throw ScanFailure.message("Налаштування змінилися. Повторіть створення PDF.") }
        cachedExport = (key, data); return data
    }
    func cleanup() { try? FileManager.default.removeItem(at: folder) }
}
