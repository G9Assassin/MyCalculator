import SwiftUI
import PDFKit

struct SavedScanView: View {
    @EnvironmentObject private var library: ScanLibrary
    @Environment(\.dismiss) private var dismiss
    let scanID: UUID
    @State private var share: ShareItem?
    @State private var exportedURL: URL?
    @State private var rename = false
    @State private var name = ""
    @State private var deleting = false
    @State private var error: String?
    private var scan: SavedScan? { library.scans.first { $0.id == scanID } }
    var body: some View {
        Group {
            if let scan {
                PDFPreview(url: library.url(scan)).accessibilityIdentifier("pdf-preview")
                    .safeAreaInset(edge: .bottom) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(scan.pages) стор. · PDF").font(.subheadline.weight(.medium)).accessibilityIdentifier("pdf-info")
                                Text(ByteCountFormatter.string(fromByteCount: Int64(scan.bytes), countStyle: .file)).font(.caption).foregroundStyle(ScanTheme.muted)
                            }
                            Spacer()
                            Button { export(scan) } label: { Label("Поділитися", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold)).padding(13).foregroundStyle(.white).background(ScanTheme.blue, in: Capsule()) }.accessibilityIdentifier("share-pdf")
                        }.padding(18).background(.white)
                    }
            } else { ContentUnavailableView("Документ недоступний", systemImage: "doc.questionmark") }
        }.navigationTitle(scan?.title ?? "PDF").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Перейменувати", systemImage: "pencil") { name = scan?.title ?? ""; rename = true }
                    Button("Надрукувати", systemImage: "printer") {
                        guard let scan else { return }; let printer = UIPrintInteractionController.shared
                        printer.printingItem = library.url(scan); printer.present(animated: true)
                    }
                    Button("Видалити", systemImage: "trash", role: .destructive) { deleting = true }
                } label: { Image(systemName: "ellipsis.circle") }
            } }
            .sheet(item: $share, onDismiss: { if let url = exportedURL { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()); exportedURL = nil } }) { item in PDFShare(url: item.url) }
            .alert("Перейменувати", isPresented: $rename) {
                TextField("Назва", text: $name)
                Button("Зберегти") { if let scan { do { try library.rename(scan, to: name) } catch { self.error = error.localizedDescription } } }
                Button("Скасувати", role: .cancel) {}
            }
            .confirmationDialog("Видалити PDF із бібліотеки?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Видалити документ", role: .destructive) { if let scan { do { try library.delete(scan); dismiss() } catch { self.error = error.localizedDescription } } }
            } message: { Text("Експортовані раніше копії залишаться у вибраних вами місцях.") }
            .alert("Потрібна увага", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func export(_ scan: SavedScan) {
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            let safe = String(scan.title.filter { $0.isLetter || $0.isNumber || " -_".contains($0) }.prefix(90))
            let url = folder.appendingPathComponent((safe.isEmpty ? "Scan" : safe) + ".pdf")
            let data = try Data(contentsOf: library.url(scan)); try data.write(to: url, options: [.atomic, .completeFileProtection])
            exportedURL = url; share = ShareItem(url: url)
        } catch { self.error = error.localizedDescription }
    }
}
