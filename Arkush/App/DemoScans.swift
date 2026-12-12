import UIKit

// Synthetic validation fixtures. These are not identity documents and contain no personal data.
@MainActor
enum DemoScans {
    static let secretBox = UnitBox(x: 0.035,y: 0.35,width: 0.93,height: 0.12)
    static func ocrChart() -> UIImage {
        let size = CGSize(width: 1200,height: 1400)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size,format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero,size: size))
            draw("SYNTHETIC FIXTURE / NOT AN ID",at: CGPoint(x: 70,y: 70),size: 28)
            draw("PUBLIC SAMPLE",at: CGPoint(x: 70,y: 220),size: 62,bold: true)
            draw("PRIVATE TOKEN 918273",at: CGPoint(x: 70,y: 520),size: 52,bold: true)
            draw("ТЕСТОВИЙ ДОКУМЕНТ",at: CGPoint(x: 70,y: 850),size: 54,bold: true)
            draw("Quality / OCR / privacy test",at: CGPoint(x: 70,y: 1200),size: 32)
        }
    }
    static func qualityChart() -> UIImage {
        let size = CGSize(width: 2400,height: 3400)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size,format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero,size: size))
            var value: UInt32 = 12345
            for y in stride(from: 300,to: 3100,by: 20) { for x in stride(from: 80,to: 2320,by: 20) {
                value = 1664525 &* value &+ 1013904223
                UIColor(red: CGFloat(value & 255) / 255,green: CGFloat((value >> 8) & 255) / 255,blue: CGFloat((value >> 16) & 255) / 255,alpha: 1).setFill()
                ctx.fill(CGRect(x: x,y: y,width: 20,height: 20))
            } }
            draw("QUALITY TEST / NOT AN ID",at: CGPoint(x: 80,y: 90),size: 70,bold: true)
            draw("Synthetic detail chart",at: CGPoint(x: 80,y: 3230),size: 50)
        }
    }
    static func markSnapshotReady(screen: String) {
        // Independent of the home view's task: PDF navigation can dismiss that view.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            let ready = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("SnapshotReady")
            try? screen.write(to: ready, atomically: true, encoding: .utf8)
        }
    }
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
    static func booklet(number: Int) -> UIImage {
        let size = CGSize(width: 1000, height: 660)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(white: 0.97, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            let marker = CGFloat((number - 1) % 5 + 1)
            UIColor(red: marker * 0.12, green: 0.25, blue: 0.85 - marker * 0.1, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: 50))
            draw("SAMPLE BOOKLET SCAN \(number)", at: CGPoint(x: 55, y: 105), size: 42, bold: true)
            draw("SYNTHETIC / NOT A PASSPORT", at: CGPoint(x: 55, y: 175), size: 25)
            draw("Scan \(number)  ->  A4 \((number + 1) / 2)", at: CGPoint(x: 55, y: 280), size: 45, bold: true)
            draw(number % 2 == 1 ? "UPPER HALF" : "LOWER HALF", at: CGPoint(x: 55, y: 360), size: 29)
            draw("No personal information", at: CGPoint(x: 55, y: 555), size: 25)
        }
    }
    static func lightChart() -> UIImage {
        let size = CGSize(width: 1000, height: 1200)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            draw("LIGHT / CONTRAST TEST", at: CGPoint(x: 70, y: 70), size: 42, bold: true)
            draw("Synthetic image - no personal data", at: CGPoint(x: 70, y: 140), size: 26)
            for (index, level) in [0.2, 0.45, 0.7, 0.88].enumerated() {
                UIColor(white: level, alpha: 1).setFill()
                ctx.fill(CGRect(x: 70, y: 240 + index * 195, width: 860, height: 145))
            }
            draw("Exposure / highlights / contrast", at: CGPoint(x: 70, y: 1080), size: 26)
        }
    }
    private static func draw(_ text: String, at point: CGPoint, size: CGFloat, bold: Bool = false) {
        (text as NSString).draw(at: point, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular), .foregroundColor: UIColor(red: 0.14, green: 0.2, blue: 0.3, alpha: 1)])
    }
    static func seed(library: ScanLibrary) throws {
        guard library.scans.isEmpty else { return }
        let cached = FileManager.default.urls(for: .documentDirectory,in: .userDomainMask)[0].appendingPathComponent("Validation",isDirectory: true)
        if FileManager.default.fileExists(atPath: cached.appendingPathComponent("ready").path) {
            for (file,title,mode) in [("demo-document.pdf","Документ · зразок",ScanMode.document),("demo-card-a4.pdf","Картка · зразок",.card),("demo-booklet-five.pdf","Книжечка · зразок",.booklet)] {
                try library.save(data: Data(contentsOf: cached.appendingPathComponent(file)),title: title,mode: mode)
            }
            return
        }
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
        let book = ScanDraft(mode: .booklet); defer { book.cleanup() }
        try book.add((1...5).map { booklet(number: $0) })
        for (name, count) in [("demo-booklet-five.pdf", 5), ("demo-booklet-even.pdf", 4), ("demo-booklet-single.pdf", 1)] {
            let pdf = try PDFService.create(pages: Array(book.pages.prefix(count)), mode: .booklet, arrangement: .vertical, scale: .actual, title: "Synthetic booklet")
            try pdf.write(to: validation.appendingPathComponent(name), options: .atomic)
            if count == 5 { try library.save(data: pdf, title: "Книжечка · зразок", mode: .booklet) }
        }
        book.pages[0].adjustments = .reducedGlare
        let correctedBook = try PDFService.create(pages: book.pages, mode: .booklet, arrangement: .vertical, scale: .actual, title: "Synthetic corrected booklet")
        try correctedBook.write(to: validation.appendingPathComponent("demo-booklet-adjusted.pdf"), options: .atomic)
        let images = validation.deletingLastPathComponent().appendingPathComponent("ValidationImages", isDirectory: true)
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        let tone = ScanDraft(mode: .document); defer { tone.cleanup() }
        try tone.add([lightChart()])
        func writeTone(_ name: String) throws {
            guard let image = tone.pages[0].image(limit: 1400), let data = image.pngData() else { throw ScanFailure.message("Tone validation image unavailable") }
            try data.write(to: images.appendingPathComponent(name), options: .atomic)
        }
        try writeTone("tone-original.png")
        tone.pages[0].adjustments.exposure = -1
        try writeTone("tone-exposure.png")
        tone.pages[0].adjustments = ToneAdjustments(highlights: 0.9)
        try writeTone("tone-highlights.png")
        tone.pages[0].adjustments = ToneAdjustments(contrast: 1.7)
        try writeTone("tone-contrast.png")
        tone.pages[0].adjustments = .reducedGlare
        try writeTone("tone-glare.png")
        tone.pages[0].adjustments = .identity
        try writeTone("tone-reset.png")
        try Data().write(to: validation.appendingPathComponent("ready"))
    }
}
