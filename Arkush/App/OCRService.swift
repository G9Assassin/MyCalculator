import UIKit
import Vision
import CoreText

enum OCRService {
    static func supportedLanguages() -> [String] {
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }
    static func recognize(_ image: UIImage) throws -> [OCRSpan] {
        guard let cg = image.cgImage else { throw ScanFailure.message("Не вдалося прочитати зображення для OCR.") }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.005
        let supported = try request.supportedRecognitionLanguages()
        let languages = ["uk-UA", "en-US"].filter { supported.contains($0) }
        if !languages.isEmpty { request.recognitionLanguages = languages }
        try VNImageRequestHandler(cgImage: cg, orientation: .up).perform([request])
        return (request.results ?? []).compactMap { observation -> OCRSpan? in
            guard let candidate = observation.topCandidates(1).first, candidate.confidence >= 0.1 else { return nil }
            let b = observation.boundingBox
            let box = UnitBox(x: Double(b.minX), y: Double(1 - b.maxY), width: Double(b.width), height: Double(b.height))
            guard box.isValid else { return nil }
            return OCRSpan(text: candidate.string, box: box, confidence: candidate.confidence)
        }.sorted { a,b in abs(a.box.y - b.box.y) > 0.01 ? a.box.y < b.box.y : a.box.x < b.box.x }
    }
    static func recognize(_ page: DraftPage) throws -> OCRSnapshot {
        guard let image = page.image(limit: 2800) else { throw ScanFailure.message("Не вдалося відкрити скан.") }
        return OCRSnapshot(fingerprint: page.fingerprint, spans: try recognize(image))
    }
    static func drawInvisible(_ spans: [OCRSpan], imageRect: CGRect, context: CGContext) {
        for span in spans where span.box.isValid && !span.text.isEmpty {
            let rect = span.box.rect(in: imageRect)
            let font = CTFontCreateWithName("Helvetica" as CFString, 16, nil)
            let text = NSAttributedString(string: span.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            let line = CTLineCreateWithAttributedString(text)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            guard width > 0, ascent + descent > 0 else { continue }
            context.saveGState()
            context.translateBy(x: rect.minX, y: rect.maxY)
            context.scaleBy(x: rect.width / CGFloat(width), y: -rect.height / (ascent + descent))
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: 0, y: descent)
            context.setTextDrawingMode(.invisible)
            CTLineDraw(line, context)
            context.restoreGState()
        }
    }
}
