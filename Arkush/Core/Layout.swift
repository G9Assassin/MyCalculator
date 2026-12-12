import Foundation
import CoreGraphics

enum PaperOrientation: String, Codable, CaseIterable, Identifiable {
    case automatic, portrait, landscape
    var id: String { rawValue }
    var title: String { switch self { case .automatic: return "Автоматично"; case .portrait: return "Книжкова"; case .landscape: return "Альбомна" } }
}

enum PageOrder {
    static func moving<Element>(_ items: [Element], from source: Int, to destination: Int) -> [Element] {
        guard items.indices.contains(source), !items.isEmpty else { return items }
        var result = items
        let item = result.remove(at: source)
        result.insert(item,at: min(max(0,destination),result.count))
        return result
    }
}

enum CardArrangement: String, Codable, CaseIterable, Identifiable {
    case vertical, horizontal
    var id: String { rawValue }
    var title: String { self == .vertical ? "Одна під одною" : "Поруч" }
}
enum CardScale: String, Codable, CaseIterable, Identifiable {
    case actual, enlarged
    var id: String { rawValue }
    var title: String { self == .actual ? "Розмір картки" : "Збільшено" }
}
enum PaperLayout {
    static let pointsPerMM: CGFloat = 72.0 / 25.4
    static let a4 = CGSize(width: 210 * pointsPerMM, height: 297 * pointsPerMM)
    static let card = CGSize(width: 85.6 * pointsPerMM, height: 53.98 * pointsPerMM)
    static func documentSize(image: CGSize, orientation: PaperOrientation) -> CGSize {
        let landscape = orientation == .landscape || (orientation == .automatic && image.width > image.height * 1.04)
        return landscape ? CGSize(width: a4.height,height: a4.width) : a4
    }
    static var bookletFrames: [CGRect] {
        let margin = 10 * pointsPerMM, gap = 8 * pointsPerMM
        let height = (a4.height - 2 * margin - gap) / 2
        return [CGRect(x: margin, y: margin, width: a4.width - 2 * margin, height: height),
                CGRect(x: margin, y: margin + height + gap, width: a4.width - 2 * margin, height: height)]
    }
    static func scanGroups(count: Int, mode: ScanMode) -> [[Int]] {
        guard count > 0 else { return [] }
        let size = mode == .document ? 1 : 2
        return stride(from: 0, to: count, by: size).map { Array($0..<min($0 + size, count)) }
    }
    static func cardFrames(arrangement: CardArrangement, scale: CardScale) -> [CGRect] {
        let gap = 12 * pointsPerMM
        let maxWidth = (arrangement == .vertical ? 180.0 : 87.0) * pointsPerMM
        let width = scale == .actual ? card.width : maxWidth
        let height = width * card.height / card.width
        if arrangement == .vertical {
            let y = (a4.height - 2 * height - gap) / 2
            return [CGRect(x: (a4.width - width) / 2, y: y, width: width, height: height),
                    CGRect(x: (a4.width - width) / 2, y: y + height + gap, width: width, height: height)]
        }
        let x = (a4.width - 2 * width - gap) / 2
        return [CGRect(x: x, y: (a4.height - height) / 2, width: width, height: height),
                CGRect(x: x + width + gap, y: (a4.height - height) / 2, width: width, height: height)]
    }
    static func fit(_ image: CGSize, inside bounds: CGRect) -> CGRect {
        guard image.width.isFinite, image.height.isFinite, image.width > 0, image.height > 0,
              bounds.width > 0, bounds.height > 0 else { return .zero }
        let factor = min(bounds.width / image.width, bounds.height / image.height)
        let size = CGSize(width: image.width * factor, height: image.height * factor)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
}

enum ScanMode: String, Identifiable, Codable {
    case document, card, booklet
    var id: String { rawValue }
    var title: String {
        switch self { case .document: return "Документ"; case .card: return "ID · 2 на 1"; case .booklet: return "Паспорт-книжечка" }
    }
    var maximumScans: Int { self == .booklet ? 40 : (self == .card ? 2 : ScanLimits.pages) }
    func outputPages(for scans: Int) -> Int { PaperLayout.scanGroups(count: scans, mode: self).count }
}

struct ToneAdjustments: Codable, Equatable, Hashable {
    var exposure = 0.0
    var brightness = 0.0
    var contrast = 1.0
    var highlights = 0.0
    var shadows = 0.0
    static let identity = ToneAdjustments()
    static let reducedGlare = ToneAdjustments(exposure: -0.25, highlights: 0.8, shadows: 0.12)
    var normalized: ToneAdjustments {
        func clamp(_ value: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double {
            value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
        }
        return ToneAdjustments(exposure: clamp(exposure, -2...1, fallback: 0),
                               brightness: clamp(brightness, -0.3...0.3, fallback: 0),
                               contrast: clamp(contrast, 0.5...2, fallback: 1),
                               highlights: clamp(highlights, 0...1, fallback: 0),
                               shadows: clamp(shadows, 0...1, fallback: 0))
    }
}
struct SavedScan: Codable, Identifiable, Hashable {
    var id: UUID
    var title: String
    var createdAt: Date
    var pages: Int
    var mode: ScanMode
    var bytes: Int
    var revision: UUID? = nil
    var fileName: String {
        if let revision { return "projects/\(id.uuidString)/\(revision.uuidString)/document.pdf" }
        return id.uuidString + ".pdf"
    }
}
enum ScanFailure: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}
enum ScanLimits {
    static let pages = 20
    static let importBytes = 50_000_000
    static func validate(_ scans: [SavedScan]) throws {
        guard Set(scans.map(\.id)).count == scans.count else { throw ScanFailure.message("Бібліотека містить повторювані записи.") }
        for scan in scans {
            guard !scan.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, scan.title.count <= 160,
                  scan.pages > 0, scan.pages <= pages, scan.bytes > 0,
                  scan.createdAt.timeIntervalSince1970.isFinite else { throw ScanFailure.message("Некоректний запис бібліотеки.") }
        }
    }
}

enum CropGeometry {
    static func isValid(_ p: [CGPoint]) -> Bool {
        guard p.count == 4, p.allSatisfy({ $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y) }) else { return false }
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4], c = p[(i + 2) % 4]
            let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if cross <= 0.002 { return false }
        }
        return true
    }
}
