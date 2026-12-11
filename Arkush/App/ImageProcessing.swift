import UIKit
import CoreImage
import Vision
import ImageIO

enum ScanFilter: String, CaseIterable, Identifiable {
    case original, gray, contrast
    var id: String { rawValue }
    var title: String {
        switch self { case .original: return "Колір"; case .gray: return "Сірий"; case .contrast: return "Контраст" }
    }
}
struct DraftPage: Identifiable {
    let id: UUID
    var url: URL
    var turns = 0
    var filter: ScanFilter = .original
    var adjustments: ToneAdjustments = .identity
    func image(limit: Int = 2200, applyFilter: Bool = true) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: limit, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        return ImageProcessing.render(UIImage(cgImage: cg), turns: turns, filter: applyFilter ? filter : .original,
                                      adjustments: applyFilter ? adjustments : .identity)
    }
}
enum ImageProcessing {
    static let context = CIContext(options: [.cacheIntermediates: false])
    static func normalize(_ image: UIImage, maximum: CGFloat = 2600) -> UIImage {
        let factor = min(1, maximum / max(image.size.width, image.size.height))
        let size = CGSize(width: max(1, image.size.width * factor), height: max(1, image.size.height * factor))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size)); image.draw(in: CGRect(origin: .zero, size: size))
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
    var previewEditor = false
    let mode: ScanMode
    let folder: URL
    init(mode: ScanMode) {
        self.mode = mode
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("scan-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                         attributes: [.protectionKey: FileProtectionType.complete])
    }
    func add(_ images: [UIImage], replacing index: Int? = nil) throws {
        let count = index == nil ? pages.count + images.count : pages.count
        guard count <= mode.maximumScans else { throw ScanFailure.message(mode == .card ? "Для картки потрібні дві сторони." : "У цьому режимі можна додати до \(mode.maximumScans) сканів.") }
        if index != nil, images.count != 1 { throw ScanFailure.message("Для однієї сторони залиште один знімок у вікні сканера.") }
        var added: [DraftPage] = []
        for image in images {
            let id = UUID(), url = folder.appendingPathComponent(UUID().uuidString + ".jpg")
            guard let data = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.92) else { throw ScanFailure.message("Не вдалося прочитати зображення.") }
            try data.write(to: url, options: [.atomic, .completeFileProtection]); added.append(DraftPage(id: id, url: url))
        }
        if let index, pages.indices.contains(index), let page = added.first { pages[index] = page }
        else { pages.append(contentsOf: added) }
    }
    func setCropped(_ image: UIImage, at index: Int) throws {
        guard pages.indices.contains(index), let data = ImageProcessing.normalize(image).jpegData(compressionQuality: 0.94) else { throw ScanFailure.message("Не вдалося зберегти обрізання.") }
        let url = folder.appendingPathComponent(UUID().uuidString + ".jpg")
        try data.write(to: url, options: [.atomic, .completeFileProtection]); pages[index].url = url
        pages[index].turns = 0
        objectWillChange.send()
    }
    func cleanup() { try? FileManager.default.removeItem(at: folder) }
}
