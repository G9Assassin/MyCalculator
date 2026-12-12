import UIKit
import PDFKit

// Called only with --snapshot. No user files are read or exported.
extension DemoScans {
    static func seedAdvanced(library: ScanLibrary) async throws {
        let directory = FileManager.default.urls(for: .documentDirectory,in: .userDomainMask)[0].appendingPathComponent("Validation12",isDirectory: true)
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        draft.title = "Редагований · зразок"
        if FileManager.default.fileExists(atPath: directory.appendingPathComponent("ready").path) {
            try draft.add([ocrChart(),document(number: 2)]); draft.pages[0].adjustments.exposure = -0.25
            try library.save(draft: draft,data: Data(contentsOf: directory.appendingPathComponent("demo-v12-edited.pdf")))
            try library.saveProfile(ToneProfile(title: "Мій профіль",filter: .original,adjustments: .reducedGlare)); return
        }
        try draft.add([ocrChart()])
        let first = try await draft.renderPDF()
        let record = try library.save(draft: draft,data: first)
        let firstURL = library.url(record)
        let reopened = try await library.editableDraft(record); defer { reopened.cleanup() }
        let sourcesEqual = try Data(contentsOf: reopened.pages[0].url) == Data(contentsOf: draft.pages[0].url)
        try reopened.add([document(number: 2)])
        reopened.pages[0].adjustments.exposure = -0.25
        let edited = try await reopened.renderPDF()
        let updated = try library.save(draft: reopened,data: edited)
        let originalIntact = try Data(contentsOf: firstURL) == first
        try library.saveProfile(ToneProfile(title: "Мій профіль",filter: .original,adjustments: .reducedGlare))

        if FileManager.default.fileExists(atPath: directory.appendingPathComponent("ready").path) { return }
        try FileManager.default.createDirectory(at: directory,withIntermediateDirectories: true)
        func write(_ data: Data,_ name: String) throws { try data.write(to: directory.appendingPathComponent(name),options: .atomic) }
        try write(edited,"demo-v12-edited.pdf")
        if let old = library.scans.first(where: { $0.mode == .card && $0.revision == nil }) {
            let imported = try await library.editableDraft(old); defer { imported.cleanup() }
            try write(try await imported.renderPDF(),"demo-v12-legacy-edited.pdf")
        }
        try write(first,"demo-v12-ocr-plain.pdf")
        draft.options.searchable = true
        try write(try await draft.renderPDF(),"demo-v12-ocr-searchable.pdf")
        draft.pages[0].redactions = [secretBox]
        draft.pages[0].ocr = OCRSnapshot(fingerprint: draft.pages[0].fingerprint,spans: [OCRSpan(text: "PRIVATE TOKEN 918273",box: secretBox,confidence: 1)])
        draft.options.watermark = "COPY FOR TESTING"; draft.title = "Public copy"
        try write(try await draft.renderPDF(),"demo-v12-private-copy.pdf")
        let chart = ScanDraft(mode: .document); defer { chart.cleanup() }; try chart.add([qualityChart()])
        var sizes: [String: Int] = [:]
        for quality in ExportQuality.allCases {
            chart.options.quality = quality
            let data = try await chart.renderPDF(); sizes[quality.rawValue] = data.count
            try write(data,"demo-v12-quality-\(quality.rawValue).pdf")
        }
        let bounds = CGRect(origin: .zero,size: PaperLayout.a4)
        let unicode = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage(); UIColor.white.setFill(); context.fill(bounds)
            OCRService.drawInvisible([OCRSpan(text: "УКРАЇНСЬКИЙ ТЕКСТ: Є І Ї Ґ",box: UnitBox(x: 0.1,y: 0.2,width: 0.8,height: 0.1),confidence: 1)],imageRect: bounds,context: context.cgContext)
        }
        try write(unicode,"demo-v12-unicode.pdf")
        let report: [String: Any] = ["sourceRoundTrip": sourcesEqual,"originalIntact": originalIntact,"sameID": record.id == updated.id,
                                    "newRevision": record.revision != updated.revision,"editedPages": updated.pages,"sizes": sizes,
                                    "supportedOCRLanguages": OCRService.supportedLanguages(),"profileSaved": !library.profiles.isEmpty]
        try write(JSONSerialization.data(withJSONObject: report,options: [.prettyPrinted,.sortedKeys]),"v12-validation.json")
        try Data().write(to: directory.appendingPathComponent("ready"))
    }
}
