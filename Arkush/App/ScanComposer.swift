import SwiftUI
import PhotosUI
import VisionKit
import AVFoundation
import UniformTypeIdentifiers

struct PageEditRequest: Identifiable { let id: UUID }

struct ScanComposer: View {
    @EnvironmentObject private var library: ScanLibrary
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    let onSaved: (SavedScan) -> Void
    @State private var camera = false
    @State private var photos = false
    @State private var pdfImport = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var targetIndex: Int?
    @State private var editing: PageEditRequest?
    @State private var busy = false
    @State private var error: String?
    @State private var discard = false
    private var canSave: Bool { draft.mode == .card ? draft.pages.count == 2 : !draft.pages.isEmpty }
    private var available: Int { draft.mode == .card ? 1 : max(1, ScanLimits.pages - draft.pages.count) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                TextField("Назва документа", text: $draft.title).font(.title2.weight(.semibold)).accessibilityIdentifier("scan-title")
                    .padding(17).background(.white, in: RoundedRectangle(cornerRadius: 18))
                if draft.mode == .card { cardContents } else { documentContents }
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.scanPage().navigationTitle(draft.mode.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрити") { if draft.pages.isEmpty { dismiss() } else { discard = true } }.disabled(busy) }
                if draft.mode == .document { ToolbarItem(placement: .topBarTrailing) { addMenu(index: nil, title: "Додати", identifier: "add-pages") } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    ScanButton(title: busy ? "Обробка…" : "Створити PDF", icon: "doc.badge.plus", disabled: !canSave || busy) { save() }
                        .accessibilityIdentifier("save-pdf")
                    Text(draft.mode == .card ? "Дві сторони на одному білому аркуші A4" : "\(draft.pages.count) / 20 сторінок · формат A4")
                        .font(.caption2).foregroundStyle(ScanTheme.muted)
                }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 7).background(ScanTheme.background.opacity(0.98))
            }
            .interactiveDismissDisabled(!draft.pages.isEmpty || busy)
            .disabled(busy)
            .overlay { if busy { ProgressView("Обробка документа…").padding(25).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)) } }
            .fullScreenCover(isPresented: $camera) {
                DocumentCamera(maximum: available) { result in
                    camera = false
                    switch result {
                    case .success(let images):
                        if !images.isEmpty { do { try draft.add(images, replacing: replacementIndex) } catch { self.error = error.localizedDescription } }
                    case .failure(let failure): error = failure.localizedDescription
                    }
                }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $photos, selection: $photoItems, maxSelectionCount: available, matching: .images)
            .onChange(of: photoItems) { _, items in if !items.isEmpty { loadPhotos(items) } }
            .fileImporter(isPresented: $pdfImport, allowedContentTypes: [.pdf]) { result in importPDF(result) }
            .sheet(item: $editing) { request in NavigationStack { PageEditor(draft: draft, pageID: request.id) } }
            .alert("Потрібна увага", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
            .confirmationDialog("Скасувати незбережений скан?", isPresented: $discard, titleVisibility: .visible) {
                Button("Скасувати скан", role: .destructive) { dismiss() }
                Button("Продовжити редагування", role: .cancel) {}
            }
    }
    private var replacementIndex: Int? { targetIndex.flatMap { draft.pages.indices.contains($0) ? $0 : nil } }
    private var cardContents: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                ScanEyebrow(title: "01 · Зніміть обидві сторони")
                Spacer()
                if draft.pages.count == 2 { Button { draft.pages.swapAt(0, 1) } label: { Image(systemName: "arrow.up.arrow.down") }.accessibilityLabel("Поміняти сторони місцями") }
            }
            ForEach(0..<2, id: \.self) { i in sideSlot(i) }
            ScanEyebrow(title: "02 · Розміщення на аркуші")
            VStack(spacing: 16) {
                Picker("Розташування", selection: $draft.arrangement) { ForEach(CardArrangement.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                Picker("Масштаб", selection: $draft.scale) { ForEach(CardScale.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                CardPaperPreview(pages: draft.pages, arrangement: draft.arrangement, scale: draft.scale).frame(maxHeight: 270)
                Text(draft.scale == .actual ? "A4 · 210 × 297 мм\nПоле кожної сторони · 85,60 × 53,98 мм" : "A4 · 210 × 297 мм\nЗбільшення зі збереженням пропорцій")
                    .font(.caption).foregroundStyle(ScanTheme.muted).multilineTextAlignment(.center)
            }.paperCard()
            Text("Перед збереженням обріжте фон до країв картки. На готовому PDF не буде рамок чи підписів.")
                .font(.caption).foregroundStyle(ScanTheme.muted).lineSpacing(3)
        }
    }
    private func sideSlot(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(index == 0 ? "Лицьова сторона" : "Зворотна сторона").font(.subheadline.weight(.semibold))
                Spacer()
                Text(draft.pages.indices.contains(index) ? "ГОТОВО" : "\(index + 1) / 2").font(.caption2.monospaced()).foregroundStyle(ScanTheme.blue)
            }
            if draft.pages.indices.contains(index) {
                HStack(spacing: 16) {
                    PageThumbnail(page: draft.pages[index]).frame(width: 105, height: 67).background(ScanTheme.background).clipShape(RoundedRectangle(cornerRadius: 7))
                    Button { editing = PageEditRequest(id: draft.pages[index].id) } label: {
                        Image(systemName: "crop.rotate").font(.title3).frame(width: 40, height: 40)
                            .background(ScanTheme.background, in: RoundedRectangle(cornerRadius: 11))
                    }.accessibilityLabel("Редагувати \(index == 0 ? "лицьову" : "зворотну") сторону")
                    Spacer(minLength: 0)
                    addMenu(index: index, title: "Змінити", identifier: "side-\(index)")
                }
            } else {
                addMenu(index: index, title: index == 0 ? "Додати лицьову сторону" : "Додати зворотну сторону", identifier: "side-\(index)")
                    .frame(maxWidth: .infinity).padding(.vertical, 18).background(ScanTheme.background, in: RoundedRectangle(cornerRadius: 14))
                    .disabled(index == 1 && draft.pages.isEmpty)
            }
        }.paperCard(17)
    }
    private var documentContents: some View {
        VStack(alignment: .leading, spacing: 14) {
            if draft.pages.isEmpty {
                VStack(spacing: 17) {
                    Image(systemName: "doc.viewfinder").font(.system(size: 47, weight: .ultraLight)).foregroundStyle(ScanTheme.blue)
                    Text("Додайте першу сторінку").font(.title3.weight(.semibold))
                    Text("Камера визначить краї. Ви зможете\nуточнити їх перед збереженням.").font(.subheadline).foregroundStyle(ScanTheme.muted).multilineTextAlignment(.center)
                    ScanButton(title: "Відкрити камеру", icon: "camera") { openCamera(index: nil) }
                    Button("Обрати з Фото") { targetIndex = nil; photoItems = []; photos = true }
                    Button("Додати PDF як скановані сторінки") { pdfImport = true }.font(.caption)
                }.padding(.vertical, 35).paperCard()
            }
            ForEach(Array(draft.pages.enumerated()), id: \.element.id) { index, page in
                HStack(spacing: 15) {
                    Button { editing = PageEditRequest(id: page.id) } label: {
                        PageThumbnail(page: page).frame(width: 70, height: 94).background(ScanTheme.background).clipShape(RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Сторінка \(index + 1)").font(.subheadline.weight(.semibold))
                        Text(page.filter.title).font(.caption).foregroundStyle(ScanTheme.muted)
                        Button("Редагувати") { editing = PageEditRequest(id: page.id) }.font(.caption)
                    }
                    Spacer()
                    Menu {
                        Button("Повернути", systemImage: "rotate.right") { draft.pages[index].turns += 1 }
                        Button("Вище", systemImage: "arrow.up") { draft.pages.swapAt(index, index - 1) }.disabled(index == 0)
                        Button("Нижче", systemImage: "arrow.down") { draft.pages.swapAt(index, index + 1) }.disabled(index == draft.pages.count - 1)
                        Button("Видалити сторінку", systemImage: "trash", role: .destructive) { draft.pages.remove(at: index) }
                    } label: { Image(systemName: "ellipsis").padding(10) }
                }.paperCard(15)
            }
            if !draft.pages.isEmpty { Text("Торкніться сторінки, щоб обрізати, повернути або змінити фільтр.").font(.caption).foregroundStyle(ScanTheme.muted) }
        }
    }
    private func addMenu(index: Int?, title: String, identifier: String) -> some View {
        Menu {
            Button("Сканувати камерою", systemImage: "camera") { openCamera(index: index) }
            Button("Обрати з Фото", systemImage: "photo") { targetIndex = index; photoItems = []; photos = true }
            if draft.mode == .document { Button("Додати PDF як скановані сторінки", systemImage: "doc") { pdfImport = true } }
            if ProcessInfo.processInfo.arguments.contains("--uitest") {
                Button("Тестовий знімок", systemImage: "testtube.2") {
                    targetIndex = index
                    do { try draft.add([draft.mode == .card ? DemoScans.card(back: index == 1) : DemoScans.document(number: draft.pages.count + 1)], replacing: replacementIndex) }
                    catch { self.error = error.localizedDescription }
                }
            }
        } label: { Label(title, systemImage: "plus").font(.subheadline.weight(.medium)) }
            .accessibilityIdentifier(identifier).disabled(busy || (draft.mode == .document && draft.pages.count >= ScanLimits.pages))
    }
    private func openCamera(index: Int?) {
        targetIndex = index
        guard VNDocumentCameraViewController.isSupported else { error = "Камера сканера недоступна на цьому пристрої. Можна додати зображення з Фото або PDF із Файлів."; return }
        Task {
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            let allowed: Bool
            switch status {
            case .authorized: allowed = true
            case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
            default: allowed = false
            }
            if allowed { camera = true } else { error = "Надайте доступ до камери в Налаштуваннях iPhone → Аркуш → Камера." }
        }
    }
    private func loadPhotos(_ items: [PhotosPickerItem]) {
        busy = true
        Task {
            defer { busy = false; photoItems = [] }
            do {
                var images: [UIImage] = []
                for item in items {
                    guard let data = try await item.loadTransferable(type: Data.self), data.count <= ScanLimits.importBytes,
                          let image = UIImage(data: data) else { throw ScanFailure.message("Не вдалося прочитати фото. Спробуйте інший файл до 50 МБ.") }
                    images.append(ImageProcessing.normalize(image))
                }
                try draft.add(images, replacing: replacementIndex)
            } catch { self.error = error.localizedDescription }
        }
    }
    private func importPDF(_ result: Result<URL, Error>) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let url = try result.get(); let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                let remaining = ScanLimits.pages - draft.pages.count
                let images = try await Task.detached { try PDFService.importPDF(url, available: remaining) }.value
                try draft.add(images)
            } catch { self.error = error.localizedDescription }
        }
    }
    private func save() {
        busy = true
        let pages = draft.pages, mode = draft.mode, arrangement = draft.arrangement, scale = draft.scale, title = draft.title
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try PDFService.create(pages: pages, mode: mode, arrangement: arrangement, scale: scale, title: title)
                }.value
                let scan = try library.save(data: data, title: title, mode: mode); onSaved(scan)
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct CropRequest: Identifiable { let id = UUID(); let image: UIImage }
struct PageEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    let pageID: UUID
    @State private var crop: CropRequest?
    @State private var error: String?
    private var index: Int? { draft.pages.firstIndex { $0.id == pageID } }
    var body: some View {
        VStack(spacing: 20) {
            if let index {
                PageThumbnail(page: draft.pages[index]).padding(15).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 15))
                Picker("Фільтр", selection: Binding(get: { draft.pages[index].filter }, set: { draft.pages[index].filter = $0 })) {
                    ForEach(ScanFilter.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                HStack(spacing: 35) {
                    Button { draft.pages[index].turns += 1 } label: { Label("Повернути", systemImage: "rotate.right") }
                    Button { if let image = draft.pages[index].image(limit: 2600, applyFilter: false) { crop = CropRequest(image: image) } } label: { Label("Обрізати", systemImage: "crop") }
                }.font(.subheadline).padding(.vertical, 15)
            }
        }.padding(20).scanPage().navigationTitle("Сторінка").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(item: $crop) { request in NavigationStack { CropEditor(image: request.image) { result in
                if let index { do { try draft.setCropped(result, at: index) } catch { self.error = error.localizedDescription } }
            } } }
            .alert("Не вдалося зберегти", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
}
