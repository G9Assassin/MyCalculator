import UIKit
import CoreImage
import PDFKit

extension DemoScans {
    static func shadowChart(shaded: Bool = true) -> UIImage {
        let size = CGSize(width: 1000,height: 700)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let clean = UIGraphicsImageRenderer(size: size,format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero,size: size))
            ("SYNTHETIC PAPER / NOT AN ID" as NSString).draw(at: CGPoint(x: 55,y: 30),withAttributes: [.font: UIFont.systemFont(ofSize: 23,weight: .semibold),.foregroundColor: UIColor.black])
            UIColor.black.setFill(); ctx.fill(CGRect(x: 80,y: 100,width: 150,height: 15))
            UIColor(white: 0.55,alpha: 1).setFill(); ctx.fill(CGRect(x: 80,y: 150,width: 240,height: 2))
            UIColor(red: 0.08,green: 0.2,blue: 0.85,alpha: 1).setFill(); ctx.fill(CGRect(x: 820,y: 100,width: 90,height: 25))
            ("SAMPLE 12345" as NSString).draw(at: CGPoint(x: 65,y: 210),withAttributes: [.font: UIFont.systemFont(ofSize: 42,weight: .medium),.foregroundColor: UIColor.black])
            ctx.cgContext.setStrokeColor(UIColor.black.cgColor); ctx.cgContext.setLineWidth(1)
            for row in 0...5 { ctx.cgContext.move(to: CGPoint(x: 60,y: 310 + row * 42)); ctx.cgContext.addLine(to: CGPoint(x: 940,y: 310 + row * 42)) }
            for column in 0...10 { ctx.cgContext.move(to: CGPoint(x: 60 + column * 88,y: 310)); ctx.cgContext.addLine(to: CGPoint(x: 60 + column * 88,y: 520)) }
            ctx.cgContext.strokePath()
            for row in 0..<5 { for column in 0..<10 {
                ("\(row * 10 + column + 1)  +" as NSString).draw(at: CGPoint(x: 67 + column * 88,y: 320 + row * 42),withAttributes: [.font: UIFont.systemFont(ofSize: 15),.foregroundColor: UIColor.black])
            } }
            if shaded {
                let colors = [UIColor(white: 0,alpha: 0.58).cgColor,UIColor(white: 0,alpha: 0.04).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),colors: colors,locations: [0,1]) { ctx.cgContext.drawLinearGradient(gradient,start: CGPoint(x: 0,y: 0),end: CGPoint(x: 1000,y: 0),options: []) }
            }
        }
        guard shaded, let input = CIImage(image: clean), let result = ImageProcessing.context.createCGImage(input.applyingFilter("CIColorMatrix",parameters: ["inputRVector": CIVector(x: 1,y: 0,z: 0,w: 0),"inputGVector": CIVector(x: 0,y: 0.94,z: 0,w: 0),"inputBVector": CIVector(x: 0,y: 0,z: 0.86,w: 0)]),from: input.extent) else { return clean }
        return UIImage(cgImage: result)
    }
    static func seedPaperValidation() async throws {
        let root = FileManager.default.urls(for: .documentDirectory,in: .userDomainMask)[0]
        let directory = root.appendingPathComponent("Validation13",isDirectory: true)
        guard !FileManager.default.fileExists(atPath: directory.appendingPathComponent("ready").path) else { return }
        try FileManager.default.createDirectory(at: directory,withIntermediateDirectories: true)
        let draft = ScanDraft(mode: .document); defer { draft.cleanup() }
        try draft.add([shadowChart()])
        #if DEBUG
        for (name,image) in ImageProcessing.paperDebugImages(shadowChart()) { try image.pngData()?.write(to: directory.appendingPathComponent("paper-debug-\(name).png")) }
        #endif
        for (name,filter) in [("original",ScanFilter.original),("clean",.cleanColor),("bw",.cleanGray)] {
            draft.pages[0].filter = filter
            let image = draft.pages[0].image(limit: 1400)
            try image?.pngData()?.write(to: directory.appendingPathComponent("paper-\(name).png"))
            let data = try await draft.renderPDF()
            try data.write(to: directory.appendingPathComponent("paper-\(name).pdf"))
        }
        draft.pages[0].filter = .cleanColor; draft.pages[0].redactions = [UnitBox(x: 0.05,y: 0.28,width: 0.65,height: 0.12)]; draft.options.searchable = true
        try await draft.renderPDF().write(to: directory.appendingPathComponent("paper-private.pdf"))
        draft.pages[0].redactions = []; draft.options.searchable = false
        try draft.add([document(number: 2)])
        try await draft.renderPDF().write(to: directory.appendingPathComponent("paper-mixed-orientation.pdf"))
        let book = ScanDraft(mode: .booklet); defer { book.cleanup() }
        try book.add((1...5).map { booklet(number: $0) })
        _ = book.move(pageID: book.pages[0].id,to: 4)
        try await book.renderPDF().write(to: directory.appendingPathComponent("paper-reordered-booklet.pdf"))
        let portrait = ScanDraft(mode: .document); defer { portrait.cleanup() }; try portrait.add([shadowChart()]); portrait.options.paperOrientation = .portrait
        try await portrait.renderPDF().write(to: directory.appendingPathComponent("paper-forced-portrait.pdf"))
        try Data().write(to: directory.appendingPathComponent("ready"))
    }
}
