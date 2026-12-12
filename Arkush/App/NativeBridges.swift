import SwiftUI
import VisionKit
import PDFKit
import AVFoundation

struct DocumentCamera: UIViewControllerRepresentable {
    var maximum: Int
    let completion: (Result<ScanImport?, Error>) -> Void
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController(); camera.delegate = context.coordinator; return camera
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(maximum: maximum, completion: completion) }
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let maximum: Int
        let completion: (Result<ScanImport?, Error>) -> Void
        init(maximum: Int, completion: @escaping (Result<ScanImport?, Error>) -> Void) { self.maximum = maximum; self.completion = completion }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { completion(.success(nil)) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { completion(.failure(error)) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            guard scan.pageCount <= maximum else {
                completion(.failure(ScanFailure.message(maximum == 1 ? "Для цієї сторони залиште один знімок у сканері." : "Дозволено не більше \(maximum) додаткових сторінок."))); return
            }
            do {
                let batch = try ScanImport()
                for index in 0..<scan.pageCount { try autoreleasepool { try batch.append(scan.imageOfPage(at: index)) } }
                completion(.success(batch))
            } catch { completion(.failure(error)) }
        }
    }
}
struct PDFPreview: UIViewRepresentable {
    let url: URL
    var query = ""
    final class Coordinator { var lastQuery = "" }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous
        view.backgroundColor = UIColor(white: 0.92, alpha: 1); view.document = PDFDocument(url: url); return view
    }
    func updateUIView(_ view: PDFView, context: Context) {
        let changed = view.document?.documentURL != url
        if changed { view.document = PDFDocument(url: url) }
        if changed || context.coordinator.lastQuery != query {
            context.coordinator.lastQuery = query
            let matches = query.isEmpty ? [] : (view.document?.findString(query, withOptions: [.caseInsensitive, .diacriticInsensitive]) ?? [])
            for match in matches { match.color = UIColor.systemYellow.withAlphaComponent(0.4) }
            view.highlightedSelections = matches
            if let first = matches.first { view.setCurrentSelection(first, animate: false); view.go(to: first) }
            else { view.clearSelection() }
        }
    }
}
struct PDFShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
struct ShareItem: Identifiable { let id = UUID(); let url: URL }

struct CropEditor: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onSave: (UIImage) -> Void
    @State private var corners = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)]
    @State private var error: String?
    @State private var detecting = false
    var body: some View {
        VStack(spacing: 22) {
            Text("Перетягніть чотири кути до країв документа.").font(.subheadline).foregroundStyle(.secondary).padding(.top)
            GeometryReader { geo in
                let bounds = PaperLayout.fit(image.size, inside: CGRect(origin: .zero, size: geo.size))
                ZStack(alignment: .topLeading) {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: bounds.width, height: bounds.height)
                    Path { p in
                        p.addRect(CGRect(origin: .zero, size: bounds.size))
                        p.move(to: point(0, size: bounds.size)); for i in 1..<4 { p.addLine(to: point(i, size: bounds.size)) }; p.closeSubpath()
                    }.fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
                    Path { p in p.move(to: point(0, size: bounds.size)); for i in 1..<4 { p.addLine(to: point(i, size: bounds.size)) }; p.closeSubpath() }
                        .stroke(ScanTheme.blue, lineWidth: 2)
                    ForEach(0..<4, id: \.self) { i in
                        Circle().fill(.white).frame(width: 26, height: 26).overlay(Circle().stroke(ScanTheme.blue, lineWidth: 4))
                            .padding(10).contentShape(Rectangle()).position(point(i, size: bounds.size))
                            .gesture(DragGesture(coordinateSpace: .named("crop")).onChanged { value in
                                corners[i] = CGPoint(x: min(1, max(0, value.location.x / bounds.width)), y: min(1, max(0, value.location.y / bounds.height)))
                            }).accessibilityLabel("Кут \(i + 1)")
                    }
                }.frame(width: bounds.width, height: bounds.height).coordinateSpace(name: "crop").offset(x: bounds.minX, y: bounds.minY)
            }
            if !CropGeometry.isValid(corners) { Text("Кути не повинні перетинатися.").font(.caption).foregroundStyle(.red) }
            Button { detect() } label: { Label(detecting ? "Шукаю краї…" : "Визначити краї", systemImage: "viewfinder") }.disabled(detecting).padding(.bottom)
        }.padding(20).background(ScanTheme.background).navigationTitle("Обрізати").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") {
                    do { let result = try ImageProcessing.crop(image, corners: corners); onSave(result); dismiss() }
                    catch { self.error = error.localizedDescription }
                }.disabled(!CropGeometry.isValid(corners)) }
            }
            .alert("Обрізання", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func point(_ i: Int, size: CGSize) -> CGPoint { CGPoint(x: corners[i].x * size.width, y: corners[i].y * size.height) }
    private func detect() {
        detecting = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { ImageProcessing.detect(image) }.value
            if let result, CropGeometry.isValid(result) { corners = result } else { error = "Краї не знайдено. Розташуйте кути вручну." }
            detecting = false
        }
    }
}
