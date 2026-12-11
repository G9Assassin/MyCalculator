import UIKit

// Synthetic validation fixtures. These are not identity documents and contain no personal data.
@MainActor
enum DemoScans {
    static func card(back: Bool) -> UIImage {
        let size = CGSize(width: 856, height: 540)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.88, green: 0.92, blue: 0.97, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.2, green: 0.3, blue: 0.65, alpha: 1).setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 856, height: 15))
            draw("SAMPLE / NOT AN ID", at: CGPoint(x: 45, y: 55), size: 35, bold: true)
            draw(back ? "BACK SIDE" : "FRONT SIDE", at: CGPoint(x: 45, y: 115), size: 24)
            if back {
                draw("Layout verification only", at: CGPoint(x: 45, y: 230), size: 30)
                draw("NO PERSONAL DATA", at: CGPoint(x: 45, y: 295), size: 25, bold: true)
            } else {
                UIColor.white.withAlphaComponent(0.8).setFill(); ctx.fill(CGRect(x: 45, y: 210, width: 155, height: 190))
                draw("TEST", at: CGPoint(x: 77, y: 285), size: 24, bold: true)
                draw("A4 · TWO SIDES", at: CGPoint(x: 240, y: 220), size: 29, bold: true)
                draw("No person or issuer", at: CGPoint(x: 240, y: 280), size: 24)
            }
            draw("SYNTHETIC SCAN FIXTURE", at: CGPoint(x: 45, y: 465), size: 21)
        }
    }
    static func document(number: Int) -> UIImage {
        let size = CGSize(width: 1240, height: 1754)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            draw("ARKUSH", at: CGPoint(x: 100, y: 100), size: 29, bold: true)
            draw("SAMPLE DOCUMENT", at: CGPoint(x: 100, y: 230), size: 55, bold: true)
            draw("Page \(number) / layout verification", at: CGPoint(x: 100, y: 325), size: 30)
            draw("This is synthetic test content.", at: CGPoint(x: 100, y: 470), size: 29)
            draw("No identity or confidential information.", at: CGPoint(x: 100, y: 525), size: 29)
            UIColor(white: 0.88, alpha: 1).setFill()
            for row in 0..<9 { ctx.fill(CGRect(x: 100, y: 690 + row * 68, width: row % 3 == 0 ? 740 : 990, height: 15)) }
            draw("A4 / 210 x 297 mm", at: CGPoint(x: 100, y: 1580), size: 25)
        }
    }
    private static func draw(_ text: String, at point: CGPoint, size: CGFloat, bold: Bool = false) {
        (text as NSString).draw(at: point, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular), .foregroundColor: UIColor(red: 0.14, green: 0.2, blue: 0.3, alpha: 1)])
    }
    static func seed(library: ScanLibrary) throws {
        guard library.scans.isEmpty else { return }
        let docs = ScanDraft(mode: .document); defer { docs.cleanup() }
        try docs.add([document(number: 1), document(number: 2)])
        let documentPDF = try PDFService.create(pages: docs.pages, mode: .document, arrangement: .vertical, scale: .actual, title: "Sample document")
        try library.save(data: documentPDF, title: "Документ · зразок", mode: .document)
        let cards = ScanDraft(mode: .card); defer { cards.cleanup() }
        try cards.add([card(back: false), card(back: true)])
        let cardPDF = try PDFService.create(pages: cards.pages, mode: .card, arrangement: .vertical, scale: .actual, title: "Synthetic card layout")
        try library.save(data: cardPDF, title: "Картка · зразок", mode: .card)
        let validation = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Validation", isDirectory: true)
        try FileManager.default.createDirectory(at: validation, withIntermediateDirectories: true)
        try cardPDF.write(to: validation.appendingPathComponent("demo-card-a4.pdf"), options: .atomic)
        try documentPDF.write(to: validation.appendingPathComponent("demo-document.pdf"), options: .atomic)
        let horizontal = try PDFService.create(pages: cards.pages, mode: .card, arrangement: .horizontal, scale: .actual, title: "Synthetic horizontal layout")
        try horizontal.write(to: validation.appendingPathComponent("demo-card-horizontal.pdf"), options: .atomic)
        let enlarged = try PDFService.create(pages: cards.pages, mode: .card, arrangement: .vertical, scale: .enlarged, title: "Synthetic enlarged layout")
        try enlarged.write(to: validation.appendingPathComponent("demo-card-enlarged.pdf"), options: .atomic)
    }
}
