import Foundation
import CoreGraphics

enum ScanFilter: String, Codable, CaseIterable, Identifiable {
    case original, gray, contrast, cleanColor, cleanGray
    var cleansPaper: Bool { self == .cleanColor || self == .cleanGray }
    var id: String { rawValue }
    var title: String {
        switch self { case .original: return "Оригінал"; case .gray: return "Сірий"; case .contrast: return "Контраст"; case .cleanColor: return "Чистий документ"; case .cleanGray: return "Документ Ч/Б" }
    }
}
enum ExportQuality: String, Codable, CaseIterable, Identifiable {
    case compact, balanced, print
    var id: String { rawValue }
    var title: String {
        switch self { case .compact: return "Компактний"; case .balanced: return "Звичайний"; case .print: return "Для друку" }
    }
    var maximumPixels: Int {
        switch self { case .compact: return 1400; case .balanced: return 2400; case .print: return 3400 }
    }
    var jpegQuality: Double {
        switch self { case .compact: return 0.58; case .balanced: return 0.82; case .print: return 0.96 }
    }
}
struct ExportOptions: Codable, Equatable, Hashable {
    var quality: ExportQuality = .balanced
    var searchable = false
    var watermark = ""
    // Missing in 1.2: nil keeps the previous portrait layout when reopening old projects.
    var paperOrientation: PaperOrientation? = .automatic
}
struct UnitBox: Codable, Equatable, Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var isValid: Bool {
        [x,y,width,height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0 && x + width <= 1.000001 && y + height <= 1.000001
    }
    func rect(in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.minX + CGFloat(x) * bounds.width, y: bounds.minY + CGFloat(y) * bounds.height,
               width: CGFloat(width) * bounds.width, height: CGFloat(height) * bounds.height)
    }
    var rotatedClockwise: UnitBox {
        UnitBox(x: max(0, min(1 - height, 1 - y - height)), y: max(0, min(1 - width, x)), width: height, height: width)
    }
    static func drag(from a: CGPoint, to b: CGPoint, size: CGSize) -> UnitBox? {
        guard [a.x,a.y,b.x,b.y,size.width,size.height].allSatisfy(\.isFinite), size.width > 0, size.height > 0 else { return nil }
        let x1 = min(1, max(0, Double(a.x / size.width))), x2 = min(1, max(0, Double(b.x / size.width)))
        let y1 = min(1, max(0, Double(a.y / size.height))), y2 = min(1, max(0, Double(b.y / size.height)))
        let result = UnitBox(x: min(x1,x2), y: min(y1,y2), width: abs(x2-x1), height: abs(y2-y1))
        return result.isValid && result.width >= 0.005 && result.height >= 0.005 ? result : nil
    }
}
struct OCRSpan: Codable, Equatable, Hashable {
    var text: String
    var box: UnitBox
    var confidence: Float
}
struct OCRSnapshot: Codable, Equatable, Hashable {
    var fingerprint: String
    var spans: [OCRSpan]
}
struct ToneProfile: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var title: String
    var filter: ScanFilter
    var adjustments: ToneAdjustments
    var cleanupStrength: Double? = nil
}
struct PageRecord: Codable {
    var id: UUID
    var contentID: UUID
    var turns: Int
    var filter: ScanFilter
    var adjustments: ToneAdjustments
    var redactions: [UnitBox]
    var fillsA4: Bool
    var ocr: OCRSnapshot?
    var cleanupStrength: Double? = nil
    var fileName: String { id.uuidString + ".jpg" }
}
struct StoredProject: Codable {
    var version = 1
    var mode: ScanMode
    var arrangement: CardArrangement
    var scale: CardScale
    var options: ExportOptions
    var pages: [PageRecord]
    func validate() throws {
        guard version == 1, !pages.isEmpty, pages.count <= mode.maximumScans,
              mode != .card || pages.count == 2, options.watermark.count <= 160,
              Set(pages.map(\.id)).count == pages.count else { throw ScanFailure.message("Некоректний проєкт документа.") }
        for page in pages {
            guard (0..<4).contains(page.turns), page.adjustments == page.adjustments.normalized,
                  page.cleanupStrength.map({ $0.isFinite && (0...1).contains($0) }) ?? true,
                  page.redactions.count <= 100, page.redactions.allSatisfy(\.isValid),
                  page.ocr?.spans.allSatisfy({ $0.box.isValid && $0.text.count <= 10000 && $0.confidence.isFinite }) ?? true else {
                throw ScanFailure.message("Некоректні налаштування скану.")
            }
        }
    }
}
