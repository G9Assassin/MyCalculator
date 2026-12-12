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
    var cleanupStrength = 0.95
    var displaySize: CGSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil), let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber, let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else { return PaperLayout.a4 }
        let size = CGSize(width: width.doubleValue,height: height.doubleValue)
        return turns % 2 == 0 ? size : CGSize(width: size.height,height: size.width)
    }
    var fingerprint: String {
        let boxes = redactions.map { "\($0.x),\($0.y),\($0.width),\($0.height)" }.joined(separator: ";")
        let a = adjustments.normalized
        return "\(contentID)-\(turns % 4)-\(filter.rawValue)-\(cleanupStrength)-\(a.exposure)-\(a.brightness)-\(a.contrast)-\(a.highlights)-\(a.shadows)-\(boxes)"
    }
    var record: PageRecord {
        PageRecord(id: id, contentID: contentID, turns: ((turns % 4) + 4) % 4, filter: filter,
                   adjustments: adjustments.normalized, redactions: redactions, fillsA4: fillsA4, ocr: ocr, cleanupStrength: cleanupStrength)
    }
    func image(limit: Int = 2200, applyFilter: Bool = true) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: limit, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let rendered = ImageProcessing.render(UIImage(cgImage: cg), turns: turns, filter: applyFilter ? filter : .original,
                                              adjustments: applyFilter ? adjustments : .identity, cleanupStrength: cleanupStrength)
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
    static func render(_ image: UIImage, turns: Int, filter: ScanFilter, adjustments: ToneAdjustments = .identity, cleanupStrength: Double = 0.95) -> UIImage {
        let count = ((turns % 4) + 4) % 4
        let size = count % 2 == 0 ? image.size : CGSize(width: image.size.height, height: image.size.width)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let rotated = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            ctx.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.rotate(by: CGFloat(count) * .pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
        let tone = adjustments.normalized
        let strength = cleanupStrength.isFinite ? min(1,max(0,cleanupStrength)) : 0.95
        if tone == .identity && (filter == .original || (filter == .cleanColor && strength == 0)) { return rotated }
        guard var output = CIImage(image: rotated) else { return rotated }
        let extent = output.extent
        if filter.cleansPaper && strength > 0 { output = cleanPaper(output,strength: strength) }
        if filter == .cleanGray {
            output = output.applyingFilter("CIColorControls",parameters: [kCIInputSaturationKey: 0])
                .applyingFilter("CIGammaAdjust",parameters: ["inputPower": 2.6])
        }
        if tone.highlights != 0 || tone.shadows != 0 {
            output = output.applyingFilter("CIHighlightShadowAdjust", parameters: ["inputHighlightAmount": 1 - tone.highlights, "inputShadowAmount": tone.shadows])
        }
        if tone.exposure != 0 { output = output.applyingFilter("CIExposureAdjust", parameters: ["inputEV": tone.exposure]) }
        output = output.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: filter == .gray || filter == .contrast || filter == .cleanGray ? 0.0 : 1.0,
                              kCIInputContrastKey: (filter == .contrast ? 1.8 : 1.0) * tone.contrast,
                              kCIInputBrightnessKey: tone.brightness])
        guard let cg = context.createCGImage(output, from: extent) else { return rotated }
        return UIImage(cgImage: cg)
    }
    private static func cleanPaper(_ input: CIImage, strength: Double, inspect: ((String,CIImage) -> Void)? = nil) -> CIImage {
        let extent = input.extent, short = min(extent.width,extent.height)
        let window = min(81,max(5,Int((short * 0.025).rounded()) | 1))
        // Estimate white from the brightest paper pixels, not independent channel maxima:
        // saturated blue ink can be brighter than paper in just the blue channel.
        let limits: [String: Any] = ["inputMinComponents": CIVector(x: 0.06,y: 0.06,z: 0.06,w: 1),"inputMaxComponents": CIVector(x: 1,y: 1,z: 1,w: 1)]
        let white = paperWhite(input)
        let balanced = white.applyingFilter("CIDivideBlendMode",parameters: [kCIInputBackgroundImageKey: input]).cropped(to: extent)
        inspect?("balanced",balanced)
        // Never blur the original text. Clamp the denominator so black areas cannot produce NaN.
        let luminance = CIVector(x: 0.2126,y: 0.7152,z: 0.0722,w: 0)
        let background = balanced.applyingFilter("CIColorMatrix",parameters: ["inputRVector": luminance,"inputGVector": luminance,"inputBVector": luminance,"inputAVector": CIVector(x: 0,y: 0,z: 0,w: 1)]).clampedToExtent()
            .applyingFilter("CIMorphologyRectangleMaximum",parameters: ["inputWidth": window,"inputHeight": window])
            .applyingFilter("CIGaussianBlur",parameters: [kCIInputRadiusKey: max(2,short * 0.006)])
            .applyingFilter("CIColorClamp",parameters: limits)
            .cropped(to: extent)
        inspect?("illumination",background)
        let corrected = background.applyingFilter("CIDivideBlendMode",parameters: [kCIInputBackgroundImageKey: balanced])
            .applyingFilter("CIColorControls",parameters: [kCIInputContrastKey: 1.03,kCIInputBrightnessKey: 0.01,kCIInputSaturationKey: 1])
            .applyingFilter("CIColorClamp",parameters: ["inputMinComponents": CIVector(x: 0,y: 0,z: 0,w: 0),"inputMaxComponents": CIVector(x: 1,y: 1,z: 1,w: 1)])
        return input.applyingFilter("CIDissolveTransition",parameters: [kCIInputTargetImageKey: corrected,kCIInputTimeKey: strength]).cropped(to: extent)
    }
    private static func paperWhite(_ input: CIImage) -> CIImage {
        let size = 32, extent = input.extent
        let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
        let scaled = input.transformed(by: CGAffineTransform(translationX: -extent.minX,y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(size) / extent.width,y: CGFloat(size) / extent.height))
        var pixels = [Float](repeating: 0,count: size * size * 4)
        pixels.withUnsafeMutableBytes { buffer in
            context.render(scaled,toBitmap: buffer.baseAddress!,rowBytes: size * 4 * MemoryLayout<Float>.size,bounds: CGRect(x: 0,y: 0,width: size,height: size),format: .RGBAf,colorSpace: space)
        }
        var samples: [(luma: Float,r: Float,g: Float,b: Float)] = []
        for i in stride(from: 0,to: pixels.count,by: 4) {
            let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
            if r.isFinite && g.isFinite && b.isFinite { samples.append((r * 0.2126 + g * 0.7152 + b * 0.0722,r,g,b)) }
        }
        samples.sort { $0.luma > $1.luma }
        guard !samples.isEmpty else { return CIImage(color: CIColor(red: 1,green: 1,blue: 1)) }
        let count = max(1,samples.count / 20)
        var r: Float = 0, g: Float = 0, b: Float = 0
        for sample in samples.prefix(count) { r += sample.r; g += sample.g; b += sample.b }
        func component(_ total: Float) -> CGFloat { CGFloat(min(1,max(0.06,total / Float(count)))) }
        let color = CGColor(colorSpace: space,components: [component(r),component(g),component(b),1])!
        return CIImage(color: CIColor(cgColor: color))
    }
    #if DEBUG
    static func paperDebugImages(_ image: UIImage) -> [(String,UIImage)] {
        guard let input = CIImage(image: image) else { return [] }
        var result: [(String,UIImage)] = []
        _ = cleanPaper(input,strength: 0.95) { name,stage in
            if let cg = context.createCGImage(stage,from: input.extent) { result.append((name,UIImage(cgImage: cg))) }
        }
        return result
    }
    #endif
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
    var defaultFilter: ScanFilter = .original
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
            page.filter = defaultFilter
            if let profile = incomingProfile { page.filter = profile.filter; page.adjustments = profile.adjustments; page.cleanupStrength = profile.cleanupStrength ?? 0.95 }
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
        if toAll { for i in pages.indices { pages[i].filter = profile.filter; pages[i].adjustments = profile.adjustments.normalized; pages[i].cleanupStrength = profile.cleanupStrength ?? 0.95 } }
        incomingProfile = includeNew ? profile : nil
    }
    func rotate(at index: Int) {
        guard pages.indices.contains(index) else { return }
        pages[index].turns = (pages[index].turns + 1) % 4
        pages[index].redactions = pages[index].redactions.map(\.rotatedClockwise)
        pages[index].ocr = nil
    }
    @discardableResult func move(pageID: UUID, to destination: Int) -> Bool {
        guard let source = pages.firstIndex(where: { $0.id == pageID }), source != min(max(0,destination),pages.count - 1) else { return false }
        pages = PageOrder.moving(pages,from: source,to: destination)
        return true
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
