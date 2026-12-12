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
    @State private var query = ""
    @State private var working = false
    @State private var editingDraft: ScanDraft?
    @State private var lastDraft: ScanDraft?
    @State private var nextSaved: SavedScan?
    @State private var pendingSaved: SavedScan?
    @State private var textDraft: ScanDraft?
    @State private var lastTextDraft: ScanDraft?
    @State private var hasTextLayer = false
    private var scan: SavedScan? { library.scans.first { $0.id == scanID } }
    var body: some View {
        Group {
            if let scan {
                PDFPreview(url: library.url(scan), query: query).accessibilityIdentifier("pdf-preview")
                    .safeAreaInset(edge: .bottom) {
                      VStack(spacing: 10) {
                        if !query.isEmpty && !hasTextLayer {
                            HStack {
                                Text("У цьому PDF ще немає текстового шару.").font(.caption).foregroundStyle(ScanTheme.muted)
                                Spacer()
                                Button("Додати OCR") { openEditor(enableSearch: true) }.font(.caption)
                            }
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(scan.pages) стор. · PDF").font(.subheadline.weight(.medium)).accessibilityIdentifier("pdf-info")
                                Text(ByteCountFormatter.string(fromByteCount: Int64(scan.bytes), countStyle: .file)).font(.caption).foregroundStyle(ScanTheme.muted)
                            }
                            Spacer()
                            Button { export(scan) } label: { Label("Поділитися", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold)).padding(13).foregroundStyle(.white).background(ScanTheme.blue, in: Capsule()) }.accessibilityIdentifier("share-pdf")
                        }
                      }.padding(18).background(.white)
                    }
            } else { ContentUnavailableView("Документ недоступний", systemImage: "doc.questionmark") }
        }.navigationTitle(scan?.title ?? "PDF").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Пошук у тексті PDF")
            .task(id: scan?.fileName) {
                if let scan { let url = library.url(scan); hasTextLayer = await Task.detached { !(PDFDocument(url: url)?.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }.value }
            }
            .disabled(working)
            .overlay { if working { ProgressView("Відкриваю документ…").padding(25).background(.regularMaterial,in: RoundedRectangle(cornerRadius: 18)) } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
              HStack(spacing: 16) {
                Button { openEditor() } label: { Image(systemName: "pencil") }.accessibilityLabel("Редагувати документ").accessibilityIdentifier("edit-saved")
                Menu {
                    Button("Редагувати документ", systemImage: "pencil") { openEditor() }
                    Button("Копія для надсилання", systemImage: "doc.on.doc") { openEditor(sharing: true) }
                    Button("Розпізнати та скопіювати текст", systemImage: "text.viewfinder") { openText() }
                    Button("Перейменувати", systemImage: "pencil") { name = scan?.title ?? ""; rename = true }
                    Button("Надрукувати", systemImage: "printer") {
                        guard let scan else { return }; let printer = UIPrintInteractionController.shared
                        printer.printingItem = library.url(scan); printer.present(animated: true)
                    }
                    Button("Видалити", systemImage: "trash", role: .destructive) { deleting = true }
                } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityIdentifier("saved-tools")
              }
            } }
            .sheet(item: $editingDraft, onDismiss: {
                lastDraft?.cleanup(); lastDraft = nil
                if let pendingSaved, pendingSaved.id != scanID { nextSaved = pendingSaved }
                pendingSaved = nil
            }) { draft in NavigationStack { ScanComposer(draft: draft) { saved in pendingSaved = saved; editingDraft = nil } } }
            .navigationDestination(item: $nextSaved) { saved in SavedScanView(scanID: saved.id) }
            .sheet(item: $textDraft, onDismiss: { lastTextDraft?.cleanup(); lastTextDraft = nil }) { draft in NavigationStack { OCRTextView(draft: draft) } }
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
    private func openEditor(sharing: Bool = false, enableSearch: Bool = false) {
        guard let scan else { return }; working = true
        Task {
            defer { working = false }
            do {
                let draft = try await library.editableDraft(scan, asCopy: sharing)
                if sharing {
                    draft.sharingCopy = true; draft.title = "Копія документа"
                    draft.options.watermark = ""
                }
                if enableSearch { draft.options.searchable = true }
                lastDraft = draft; editingDraft = draft
            } catch { self.error = error.localizedDescription }
        }
    }
    private func openText() {
        guard let scan else { return }; working = true
        Task {
            defer { working = false }
            do { let draft = try await library.editableDraft(scan); lastTextDraft = draft; textDraft = draft }
            catch { self.error = error.localizedDescription }
        }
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
