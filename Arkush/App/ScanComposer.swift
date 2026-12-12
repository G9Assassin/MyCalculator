import SwiftUI
import PhotosUI
import VisionKit
import AVFoundation
import UniformTypeIdentifiers

struct PageEditRequest: Identifiable { let id: UUID }
enum ComposerTool: String, Identifiable { case batch, ocr, export, order; var id: String { rawValue } }

struct ScanComposer: View {
    @EnvironmentObject private var library: ScanLibrary
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    let onSaved: (SavedScan) -> Void
    @State private var camera = false
    @State private var systemCamera = false
    @State private var tool: ComposerTool?
    @State private var photos = false
    @State private var pdfImport = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var targetIndex: Int?
    @State private var editing: PageEditRequest?
    @State private var busy = false
    @State private var error: String?
    @State private var discard = false
    private var canSave: Bool { draft.mode == .card ? draft.pages.count == 2 : !draft.pages.isEmpty }
    private var available: Int { draft.mode == .card || replacementIndex != nil ? 1 : max(1, draft.mode.maximumScans - draft.pages.count) }
    private var summary: String {
        if draft.mode == .card { return "Дві сторони на одному білому аркуші A4" }
        if draft.mode == .booklet { return "Сканів: \(draft.pages.count) / 40 · Аркушів A4: \(draft.mode.outputPages(for: draft.pages.count))" }
        return "\(draft.pages.count) / 20 сторінок · формат A4"
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                TextField("Назва документа", text: $draft.title).font(.title2.weight(.semibold)).accessibilityIdentifier("scan-title")
                    .padding(17).background(.white, in: RoundedRectangle(cornerRadius: 18))
                if draft.legacyImport {
                    Label("Цей PDF створено старою версією. Редагуються готові сторінки A4; окремі початкові скани в ньому не зберігалися.", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(ScanTheme.muted).paperCard(15)
                }
                if draft.sharingCopy {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Окрема копія для надсилання", systemImage: "doc.on.doc").font(.subheadline.weight(.semibold))
                        Text("Оригінал залишиться окремо. Відкрийте скан → «Закрити дані», а позначку копії додайте в параметрах PDF.").font(.caption).foregroundStyle(ScanTheme.muted)
                        Button("Позначка та якість копії") { tool = .export }.font(.caption)
                    }.paperCard(16)
                }
                if let profile = draft.incomingProfile { Label("Нові скани: \(profile.title)", systemImage: "slider.horizontal.3").font(.caption).foregroundStyle(ScanTheme.blue) }
                if draft.mode == .card { cardContents }
                else if draft.mode == .booklet { bookletContents }
                else { documentContents }
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.scanPage().navigationTitle(draft.mode.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрити") { if draft.pages.isEmpty { dismiss() } else { discard = true } }.disabled(busy) }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Порядок сканів",systemImage: "square.grid.2x2") { tool = .order }.disabled(draft.pages.count < 2)
                        Button("Пакетна обробка й профілі", systemImage: "slider.horizontal.3") { tool = .batch }
                        Button("Розпізнати текст", systemImage: "text.viewfinder") { tool = .ocr }.disabled(draft.pages.isEmpty)
                        Button("Якість і параметри PDF", systemImage: "doc.badge.gearshape") { tool = .export }
                        if draft.editingScanID != nil { Button("Зберегти окрему копію", systemImage: "doc.on.doc") { save(asCopy: true) }.disabled(!canSave) }
                    } label: { Image(systemName: "ellipsis.circle") }.accessibilityIdentifier("composer-tools")
                }
                ToolbarItem(placement: .topBarTrailing) { Button { tool = .order } label: { Image(systemName: "square.grid.2x2") }.disabled(draft.pages.count < 2).accessibilityLabel("Порядок сканів").accessibilityIdentifier("reorder-pages") }
                if draft.mode != .card { ToolbarItem(placement: .topBarTrailing) { addMenu(index: nil, title: "Додати", identifier: "add-pages") } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    ScanButton(title: busy ? "Обробка…" : (draft.editingScanID == nil ? "Створити PDF" : "Зберегти зміни"), icon: "doc.badge.plus", disabled: !canSave || busy) { save() }
                        .accessibilityIdentifier("save-pdf")
                    Text(summary).font(.caption2).foregroundStyle(ScanTheme.muted).accessibilityIdentifier("composer-summary")
                }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 7).background(ScanTheme.background.opacity(0.98))
            }
            .interactiveDismissDisabled(!draft.pages.isEmpty || busy)
            .disabled(busy)
            .overlay { if busy { ProgressView("Обробка документа…").padding(25).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)) } }
            .fullScreenCover(isPresented: $camera) {
              if systemCamera {
                DocumentCamera(maximum: available) { result in
                    camera = false
                    switch result {
                    case .success(let batch):
                        if let batch { defer { batch.cleanup() }; do { try draft.adopt(batch, replacing: replacementIndex) } catch { self.error = error.localizedDescription } }
                    case .failure(let failure): error = failure.localizedDescription
                    }
                }.ignoresSafeArea()
              } else {
                CaptureCameraView(maximum: available, singleReplacement: replacementIndex != nil || draft.mode == .card) { image in
                    try draft.add([image], replacing: replacementIndex)
                }
              }
            }
            .photosPicker(isPresented: $photos, selection: $photoItems, maxSelectionCount: available, matching: .images)
            .onChange(of: photoItems) { _, items in if !items.isEmpty { loadPhotos(items) } }
            .fileImporter(isPresented: $pdfImport, allowedContentTypes: [.pdf]) { result in importPDF(result) }
            .sheet(item: $editing) { request in NavigationStack { PageEditor(draft: draft, pageID: request.id) } }
            .sheet(item: $tool) { item in NavigationStack {
                switch item {
                case .batch: BatchProfilesView(draft: draft)
                case .ocr: OCRTextView(draft: draft)
                case .export: ExportOptionsView(draft: draft)
                case .order: ScanOrderView(draft: draft)
                }
            } }
            .task {
                if let requested = draft.previewTool { draft.previewTool = nil; tool = requested }
                else if draft.previewEditor, let page = draft.pages.first { draft.previewEditor = false; editing = PageEditRequest(id: page.id) }
            }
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
                        Button("Повернути", systemImage: "rotate.right") { draft.rotate(at: index) }
                        Button("Перезняти сторінку", systemImage: "camera") { openCamera(index: index) }.disabled(!page.redactions.isEmpty)
                        Button("Замінити з Фото", systemImage: "photo") { targetIndex = index; photoItems = []; photos = true }.disabled(!page.redactions.isEmpty)
                        if !page.redactions.isEmpty { Text("Перед заміною скиньте закриті ділянки.") }
                        Button("Вище", systemImage: "arrow.up") { draft.pages.swapAt(index, index - 1) }.disabled(index == 0)
                        Button("Нижче", systemImage: "arrow.down") { draft.pages.swapAt(index, index + 1) }.disabled(index == draft.pages.count - 1)
                        Button("Видалити сторінку", systemImage: "trash", role: .destructive) { draft.pages.remove(at: index) }
                    } label: { Image(systemName: "ellipsis").padding(10) }
                }.paperCard(15)
            }
            if !draft.pages.isEmpty { Text("Торкніться сторінки, щоб обрізати, повернути або змінити фільтр.").font(.caption).foregroundStyle(ScanTheme.muted) }
        }
    }
    private var bookletContents: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Два скани — один A4", systemImage: "book.closed").font(.headline)
                Text("Зробіть скан, перегорніть сторінку й зробіть наступний. Пари 1–2, 3–4, 5–6 розмістяться одна під одною в одному PDF.")
                    .font(.subheadline).foregroundStyle(ScanTheme.muted).lineSpacing(3)
            }.paperCard(18)
            if draft.pages.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "book.closed").font(.system(size: 42, weight: .ultraLight)).foregroundStyle(ScanTheme.blue)
                    Text("Почніть із першого скану").font(.headline)
                    ScanButton(title: "Сканувати першу сторінку", icon: "camera") { openCamera(index: nil) }
                    Button("Обрати з Фото") { targetIndex = nil; photoItems = []; photos = true }
                }.padding(.vertical, 15).paperCard()
            }
            ForEach(Array(stride(from: 0, to: draft.pages.count, by: 2)), id: \.self) { first in
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("A4 №\(first / 2 + 1)").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(first + 1 < draft.pages.count ? "ПАРА ГОТОВА" : "БЕЗ ПАРИ")
                            .font(.caption2.monospaced()).foregroundStyle(ScanTheme.blue)
                    }
                    HStack(alignment: .top, spacing: 16) {
                        BookletPaperPreview(pages: Array(draft.pages[first..<min(first + 2, draft.pages.count)]))
                            .frame(width: 91).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 16) {
                            bookletScan(first)
                            if first + 1 < draft.pages.count { bookletScan(first + 1) }
                            else { Text("Наступний скан заповнить нижню половину. Можна зберегти й без нього.").font(.caption).foregroundStyle(ScanTheme.muted) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.paperCard(16)
            }
            if !draft.pages.isEmpty {
                ScanButton(title: "Наступний скан · №\(draft.pages.count + 1)", icon: "camera", disabled: draft.pages.count >= draft.mode.maximumScans) { openCamera(index: nil) }
                Text("Через меню скану можна змінити порядок, перезняти чи видалити сторінку. Пари перебудуються автоматично.")
                    .font(.caption).foregroundStyle(ScanTheme.muted)
            }
        }
    }
    private func bookletScan(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Скан №\(index + 1)").font(.subheadline.weight(.medium))
                Spacer(minLength: 4)
                Menu {
                    Button("Перезняти", systemImage: "camera") { openCamera(index: index) }.disabled(!draft.pages[index].redactions.isEmpty)
                    Button("Замінити з Фото", systemImage: "photo") { targetIndex = index; photoItems = []; photos = true }.disabled(!draft.pages[index].redactions.isEmpty)
                    if !draft.pages[index].redactions.isEmpty { Text("Перед заміною скиньте закриті ділянки.") }
                    Button("Вище", systemImage: "arrow.up") { draft.pages.swapAt(index, index - 1) }.disabled(index == 0)
                    Button("Нижче", systemImage: "arrow.down") { draft.pages.swapAt(index, index + 1) }.disabled(index + 1 == draft.pages.count)
                    Button("Видалити", systemImage: "trash", role: .destructive) { draft.pages.remove(at: index) }
                } label: { Image(systemName: "ellipsis").frame(width: 30, height: 28).contentShape(Rectangle()) }
                    .accessibilityLabel("Дії зі сканом \(index + 1)")
            }
            Button { editing = PageEditRequest(id: draft.pages[index].id) } label: {
                Label("Налаштувати", systemImage: "slider.horizontal.3").font(.caption)
            }.accessibilityIdentifier("edit-scan-\(index)")
            Text(draft.pages[index].adjustments == .identity ? draft.pages[index].filter.title : "Корекцію світла застосовано")
                .font(.caption2).foregroundStyle(ScanTheme.muted)
        }
    }
    private func addMenu(index: Int?, title: String, identifier: String) -> some View {
        Menu {
            Button("Сканувати камерою", systemImage: "camera") { openCamera(index: index) }
            Button("Системний сканер", systemImage: "doc.viewfinder") { openCamera(index: index, useSystem: true) }
            Button("Обрати з Фото", systemImage: "photo") { targetIndex = index; photoItems = []; photos = true }
            if draft.mode != .card { Button("Додати PDF як скановані сторінки", systemImage: "doc") { pdfImport = true } }
            if ProcessInfo.processInfo.arguments.contains("--uitest") {
                Button("Тестовий знімок", systemImage: "testtube.2") {
                    targetIndex = index
                    do {
                        let image = draft.mode == .card ? DemoScans.card(back: index == 1)
                            : (draft.mode == .booklet ? DemoScans.booklet(number: draft.pages.count + 1) : DemoScans.document(number: draft.pages.count + 1))
                        try draft.add([image], replacing: replacementIndex)
                    }
                    catch { self.error = error.localizedDescription }
                }
            }
        } label: { Label(title, systemImage: "plus").font(.subheadline.weight(.medium)) }
            .accessibilityIdentifier(identifier).disabled(busy || (index == nil && draft.pages.count >= draft.mode.maximumScans))
    }
    private func openCamera(index: Int?, useSystem: Bool = false) {
        targetIndex = index
        systemCamera = useSystem
        if !useSystem && (ProcessInfo.processInfo.arguments.contains("--uitest") || ProcessInfo.processInfo.arguments.contains("--snapshot")) { camera = true; return }
        if useSystem && !VNDocumentCameraViewController.isSupported { error = "Системний сканер недоступний. Оберіть камеру або Фото."; return }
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
                let batch = try ScanImport(); defer { batch.cleanup() }
                for item in items {
                    guard let data = try await item.loadTransferable(type: Data.self), data.count <= ScanLimits.importBytes else { throw ScanFailure.message("Не вдалося прочитати фото. Спробуйте інший файл до 50 МБ.") }
                    try await Task.detached { try autoreleasepool { try batch.append(data: data) } }.value
                }
                try draft.adopt(batch, replacing: replacementIndex)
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
                let remaining = draft.mode.maximumScans - draft.pages.count
                let batch = try await Task.detached { try PDFService.importPDF(url, available: remaining) }.value
                defer { batch.cleanup() }; try draft.adopt(batch)
            } catch { self.error = error.localizedDescription }
        }
    }
    private func save(asCopy: Bool = false) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let data = try await draft.renderPDF()
                let scan = try library.save(draft: draft, data: data, asCopy: asCopy); onSaved(scan)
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
    @State private var showOriginal = false
    @State private var pageTool: PageEditorTool?
    private var index: Int? { draft.pages.firstIndex { $0.id == pageID } }
    var body: some View {
        ScrollView {
          VStack(spacing: 18) {
            if let index {
                PageThumbnail(page: draft.pages[index], showOriginal: showOriginal).padding(12).frame(maxWidth: .infinity).frame(height: 245)
                    .background(.white, in: RoundedRectangle(cornerRadius: 15))
                Toggle("Показати оригінал", isOn: $showOriginal).font(.subheadline).accessibilityIdentifier("compare-original")
                VStack(spacing: 12) {
                    HStack {
                        Text("Обробка").font(.subheadline.weight(.medium))
                        Spacer()
                        Picker("Обробка", selection: Binding(get: { draft.pages[index].filter }, set: { draft.pages[index].filter = $0 })) {
                            ForEach(ScanFilter.allCases) { Text($0.title).tag($0) }
                        }.pickerStyle(.menu).accessibilityIdentifier("scan-processing")
                    }
                    if draft.pages[index].filter.cleansPaper {
                        ToneSlider(title: "Очищення фону й тіней",value: Binding(get: { draft.pages[index].cleanupStrength },set: { draft.pages[index].cleanupStrength = $0 }),range: 0...1,unit: .percent,identifier: "cleanup-strength")
                        Text("Для паперу й бланків. Для фотографій, карток і кольорового фону оберіть «Оригінал». Джерело збережене; порівняйте тонкі лінії та рукопис.").font(.caption).foregroundStyle(ScanTheme.muted)
                    }
                }.paperCard(16).disabled(showOriginal)
                VStack(spacing: 15) {
                    HStack {
                        Label("Світло й контраст", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                        Spacer()
                        Button("Скинути") { draft.pages[index].adjustments = .identity; draft.pages[index].filter = .original }
                            .font(.caption).accessibilityIdentifier("reset-tones")
                            .disabled(draft.pages[index].adjustments == .identity && draft.pages[index].filter == .original)
                    }
                    Button { draft.pages[index].adjustments = .reducedGlare } label: {
                        Label("Приглушити засвіти", systemImage: "sun.max")
                    }.font(.subheadline).buttonStyle(.bordered).frame(maxWidth: .infinity).accessibilityIdentifier("reduce-glare")
                    ToneSlider(title: "Експозиція", value: toneBinding(\.exposure), range: -2...1, unit: .ev, identifier: "tone-exposure")
                    ToneSlider(title: "Яскравість", value: toneBinding(\.brightness), range: -0.3...0.3, unit: .signedPercent, identifier: "tone-brightness")
                    ToneSlider(title: "Контраст", value: toneBinding(\.contrast), range: 0.5...2, unit: .percent, identifier: "tone-contrast")
                    ToneSlider(title: "Приглушення світлих ділянок", value: toneBinding(\.highlights), range: 0...1, unit: .percent, identifier: "tone-highlights")
                    ToneSlider(title: "Освітлення тіней", value: toneBinding(\.shadows), range: 0...1, unit: .percent, identifier: "tone-shadows")
                }.paperCard(17).disabled(showOriginal)
                HStack(spacing: 25) {
                    Button { draft.rotate(at: index) } label: { Label("Повернути", systemImage: "rotate.right") }
                    Button { if let image = draft.pages[index].unmaskedImage(limit: 4000, applyFilter: false) { crop = CropRequest(image: image) } } label: { Label("Обрізати", systemImage: "crop") }.disabled(!draft.pages[index].redactions.isEmpty)
                }.font(.subheadline).padding(.vertical, 15)
                Button { pageTool = .privacy } label: { Label("Закрити конфіденційні дані", systemImage: "rectangle.fill") }.font(.subheadline).accessibilityIdentifier("mask-data")
                if !draft.pages[index].redactions.isEmpty { Text("Перед зміною обрізання скиньте закриті ділянки та закрийте дані знову після обрізання.").font(.caption).foregroundStyle(ScanTheme.muted) }
                Text("Корекція змінює лише цей скан. У PDF буде та сама обробка, що й у перегляді. Повністю вибілені деталі краще перезняти без відблиску.")
                    .font(.caption).foregroundStyle(ScanTheme.muted).lineSpacing(3)
            }
          }.padding(20)
        }.scanPage().navigationTitle("Налаштування скану").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Розпізнати текст", systemImage: "text.viewfinder") { pageTool = .ocr }
                        Button("Обробка для всіх і профілі", systemImage: "slider.horizontal.3") { pageTool = .batch }
                        Button("Закрити дані", systemImage: "rectangle.fill") { pageTool = .privacy }
                    } label: { Image(systemName: "ellipsis.circle") }.accessibilityIdentifier("page-tools")
                }
            }
            .sheet(item: $crop) { request in NavigationStack { CropEditor(image: request.image) { result in
                if let index { do { try draft.setCropped(result, at: index) } catch { self.error = error.localizedDescription } }
            } } }
            .sheet(item: $pageTool) { item in NavigationStack {
                switch item {
                case .privacy: PrivacyMaskView(draft: draft, pageID: pageID)
                case .ocr: OCRTextView(draft: draft, pageIDs: [pageID])
                case .batch: BatchProfilesView(draft: draft, selectedIndex: index ?? 0)
                }
            } }
            .task {
                if let requested = draft.previewPageTool {
                    try? await Task.sleep(for: .milliseconds(900))
                    guard !Task.isCancelled else { return }
                    draft.previewPageTool = nil; pageTool = requested
                }
            }
            .alert("Не вдалося зберегти", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func toneBinding(_ keyPath: WritableKeyPath<ToneAdjustments, Double>) -> Binding<Double> {
        Binding(get: { index.map { draft.pages[$0].adjustments[keyPath: keyPath] } ?? ToneAdjustments.identity[keyPath: keyPath] },
                set: { value in if let index { draft.pages[index].adjustments[keyPath: keyPath] = value } })
    }
}
enum PageEditorTool: String, Identifiable { case privacy, ocr, batch; var id: String { rawValue } }

struct ToneSlider: View {
    enum Unit { case ev, percent, signedPercent }
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: Unit
    let identifier: String
    private var display: String {
        switch unit {
        case .ev: return String(format: "%+.2f EV", value)
        case .percent: return "\(Int((value * 100).rounded()))%"
        case .signedPercent: return String(format: "%+.0f%%", value * 100)
        }
    }
    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(title).font(.caption)
                Spacer(minLength: 8)
                Text(display).font(.caption.monospacedDigit()).foregroundStyle(ScanTheme.muted)
            }
            Slider(value: $value, in: range, step: 0.01).accessibilityLabel(title)
                .accessibilityValue(display).accessibilityIdentifier(identifier)
        }
    }
}
