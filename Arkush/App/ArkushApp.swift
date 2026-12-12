import SwiftUI

@main
struct ArkushApp: App {
    @StateObject private var library = ScanLibrary(snapshot: ProcessInfo.processInfo.arguments.contains("--snapshot") || ProcessInfo.processInfo.arguments.contains("--uitest"))
    var body: some Scene {
        WindowGroup {
            NavigationStack { ScanHome() }.environmentObject(library).tint(ScanTheme.blue)
                .foregroundStyle(ScanTheme.ink).preferredColorScheme(.light)
                .alert("Потрібна увага", isPresented: Binding(get: { library.error != nil }, set: { if !$0 { library.error = nil } })) {
                    Button("Зрозуміло", role: .cancel) { library.error = nil }
                } message: { Text(library.error ?? "") }
        }
    }
}

struct ScanHome: View {
    @EnvironmentObject private var library: ScanLibrary
    @State private var draft: ScanDraft?
    @State private var lastDraft: ScanDraft?
    @State private var pendingScan: SavedScan?
    @State private var selected: SavedScan?
    @State private var search = ""
    @State private var prepared = false
    @State private var previewCamera = false
    private var filtered: [SavedScan] { library.scans.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 9) {
                        ScanEyebrow(title: "Ваш кишеньковий сканер")
                        Text("Папери —\nу порядок.").font(.system(size: 37, weight: .semibold, design: .rounded)).tracking(-1.3)
                    }
                    Spacer()
                    Image(systemName: "doc.viewfinder").font(.system(size: 29, weight: .light)).foregroundStyle(ScanTheme.blue)
                        .frame(width: 64, height: 72).background(.white, in: RoundedRectangle(cornerRadius: 21)).rotationEffect(.degrees(7)).padding(.top, 22)
                }.padding(.top, 9)
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Image(systemName: "viewfinder").font(.title).foregroundStyle(ScanTheme.blue)
                        Spacer()
                        Text("PDF · A4").font(.caption.monospaced().weight(.medium)).foregroundStyle(ScanTheme.muted)
                    }
                    Text("Сканувати документ").font(.title2.weight(.semibold))
                    Text("Один аркуш або цілий пакет —\nу готовий PDF.").font(.subheadline).foregroundStyle(ScanTheme.muted).lineSpacing(3)
                    ScanButton(title: "Новий скан", icon: "camera") { start(.document) }.accessibilityIdentifier("new-document")
                }.paperCard(23)
                Button { start(.card) } label: {
                    HStack(spacing: 18) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.65)).frame(width: 57, height: 36).rotationEffect(.degrees(-13)).offset(x: -6, y: -8)
                            RoundedRectangle(cornerRadius: 7).fill(.white).frame(width: 57, height: 36).overlay(Image(systemName: "person.text.rectangle").foregroundStyle(ScanTheme.ink)).offset(x: 3, y: 9)
                        }.frame(width: 65, height: 65)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Дві сторони. Один A4.").font(.subheadline.weight(.semibold))
                            Text("ID-картка або посвідчення водія").font(.caption).foregroundStyle(ScanTheme.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.subheadline)
                    }.padding(21).background(ScanTheme.peach, in: RoundedRectangle(cornerRadius: 24))
                }.buttonStyle(.plain).accessibilityIdentifier("new-card")
                Button { start(.booklet) } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "book.closed").font(.system(size: 28, weight: .light))
                            .foregroundStyle(ScanTheme.blue).frame(width: 54, height: 58)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Паспорт-книжечка").font(.subheadline.weight(.semibold))
                            Text("Кожні два скани — на одному A4.\nУсі аркуші — в одному PDF.")
                                .font(.caption).foregroundStyle(ScanTheme.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.subheadline)
                    }.padding(20).background(ScanTheme.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
                }.buttonStyle(.plain).accessibilityIdentifier("new-booklet")
                HStack { Text("Мої документи").font(.title3.weight(.semibold)); Spacer(); Text("\(library.scans.count)").font(.caption.monospaced()).foregroundStyle(ScanTheme.muted) }
                if library.scans.isEmpty { EmptyScans() }
                else if filtered.isEmpty { Text("Нічого не знайдено.").foregroundStyle(ScanTheme.muted).padding(.vertical) }
                else {
                    LazyVStack(spacing: 12) { ForEach(filtered) { scan in
                        Button { selected = scan } label: { savedRow(scan) }.buttonStyle(.plain)
                    } }
                }
                HStack(spacing: 7) { Image(systemName: "iphone"); Text("Обробка й бібліотека — на цьому iPhone") }
                    .font(.caption2).foregroundStyle(ScanTheme.muted).frame(maxWidth: .infinity).padding(.vertical, 7)
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.scanPage().navigationTitle("Аркуш").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { AboutScanView() } label: { Image(systemName: "info.circle") } } }
            .searchable(text: $search, prompt: "Знайти документ")
            .sheet(item: $draft, onDismiss: {
                lastDraft?.cleanup(); lastDraft = nil
                if let scan = pendingScan { selected = scan; pendingScan = nil }
            }) { draft in NavigationStack { ScanComposer(draft: draft) { scan in pendingScan = scan; self.draft = nil } } }
            .navigationDestination(item: $selected) { scan in SavedScanView(scanID: scan.id) }
            .task {
                guard !prepared else { return }; prepared = true
                if ProcessInfo.processInfo.arguments.contains("--snapshot") {
                    do { try DemoScans.seed(library: library); try await DemoScans.seedAdvanced(library: library); try await DemoScans.seedPaperValidation() } catch { library.error = error.localizedDescription; return }
                    let args = ProcessInfo.processInfo.arguments
                    var screen = "home"
                    if let i = args.firstIndex(of: "--screen"), args.indices.contains(i + 1) {
                        screen = args[i + 1]
                        switch args[i + 1] {
                        case "card": start(.card, sample: true)
                        case "document": start(.document, sample: true)
                        case "booklet": start(.booklet, sample: true)
                        case "booklet-pdf": selected = library.scans.first { $0.mode == .booklet }
                        case "adjustments": start(.document, sample: true, openEditor: true)
                        case "pdf": selected = library.scans.first { $0.mode == .card }
                        case "saved-edit":
                            if let record = library.scans.first(where: { $0.revision != nil }) {
                                do { let created = try await library.editableDraft(record); lastDraft = created; draft = created } catch { library.error = error.localizedDescription }
                            }
                        case "batch", "export", "ocr", "privacy":
                            let created = ScanDraft(mode: .document)
                            try? created.add([DemoScans.ocrChart(),DemoScans.document(number: 2)])
                            created.title = screen == "privacy" ? "Копія документа" : "Документ · зразок"
                            if screen == "privacy" { created.pages[0].redactions = [DemoScans.secretBox]; created.previewEditor = true; created.previewPageTool = .privacy; created.sharingCopy = true }
                            if screen == "ocr" { created.previewTool = .ocr }
                            if screen == "batch" { created.pages[0].adjustments = .reducedGlare; created.previewTool = .batch }
                            if screen == "export" { created.options.searchable = true; created.options.watermark = "Копія для надсилання"; created.previewTool = .export }
                            lastDraft = created; draft = created
                        case "camera": previewCamera = true
                        case "order":
                            let created = ScanDraft(mode: .booklet); try? created.add((1...10).map { DemoScans.booklet(number: $0) }); created.previewTool = .order; lastDraft = created; draft = created
                        case "paper":
                            let created = ScanDraft(mode: .document); try? created.add([DemoScans.shadowChart()]); created.pages[0].filter = .cleanColor; created.previewEditor = true; created.title = "Очищення паперу"; lastDraft = created; draft = created
                        default: break
                        }
                    }
                    if screen != "ocr" { DemoScans.markSnapshotReady(screen: screen) }
                }
            }
            .fullScreenCover(isPresented: $previewCamera) { CaptureCameraView(maximum: 20,singleReplacement: false) { _ in } }
    }
    private func start(_ mode: ScanMode, sample: Bool = false, openEditor: Bool = false) {
        let created = ScanDraft(mode: mode)
        created.defaultFilter = mode == .document ? .cleanColor : .original
        if sample {
            let samples = mode == .card ? [DemoScans.card(back: false), DemoScans.card(back: true)]
                : (mode == .booklet ? (1...5).map { DemoScans.booklet(number: $0) } : [DemoScans.document(number: 1), DemoScans.document(number: 2)])
            try? created.add(samples)
            created.title = mode == .card ? "Картка · зразок" : (mode == .booklet ? "Книжечка · зразок" : "Документ · зразок")
            if openEditor {
                try? created.add([DemoScans.lightChart()], replacing: 0)
                created.pages[0].adjustments = .reducedGlare; created.previewEditor = true
            }
        }
        lastDraft = created; draft = created
    }
    private func savedRow(_ scan: SavedScan) -> some View {
        HStack(spacing: 16) {
            SavedThumbnail(url: library.url(scan)).frame(width: 48, height: 65).background(ScanTheme.background).clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 7) {
                Text(scan.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text("\(scan.pages) стор. · \(ByteCountFormatter.string(fromByteCount: Int64(scan.bytes), countStyle: .file))")
                    .font(.caption).foregroundStyle(ScanTheme.muted)
            }
            Spacer(minLength: 3)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(ScanTheme.muted)
        }.paperCard(15)
    }
}

struct AboutScanView: View {
    var body: some View {
        List {
            Section("Аркуш · 1.3") {
                Label("Перетягування сканів пальцем",systemImage: "hand.draw")
                Label("Очищення тіней і відтінку паперу",systemImage: "doc.text.viewfinder")
                Label("Сканування камерою", systemImage: "camera")
                Label("Дві сторони картки на A4", systemImage: "rectangle.on.rectangle")
                Label("Паспорт-книжечка: два скани на A4", systemImage: "book.closed")
                Label("Імпорт фото та PDF", systemImage: "square.and.arrow.down")
                Label("Фільтри та ручна корекція світла", systemImage: "slider.horizontal.3")
                Label("Повторне редагування збережених документів", systemImage: "pencil")
                Label("Пакетна обробка й власні профілі", systemImage: "square.stack")
                Label("Розпізнавання тексту на iPhone", systemImage: "text.viewfinder")
                Label("Закриття даних і позначка копії", systemImage: "rectangle.fill")
            }
            Section("Камера") {
                Text("У власній камері світло регулюється повзунком EV ще до знімка. Дотик задає фокус; доступні автообрізання та ліхтарик. Знімки додаються до документа по одному. Системний сканер також доступний у меню додавання.")
                Text("Індикатор дуже яскравих ділянок орієнтовний: білий папір також може його викликати. Перед знімком перевірте різкість і змініть кут, якщо видно відблиск.")
            }
            Section("Редагування й копії") {
                Text("Версія 1.2 зберігає окремі скани до застосування фільтрів і PDF, тому нові документи можна відкрити повторно. Це займає додаткове місце. Попередня версія документа залишається в приватному сховищі до видалення документа.")
                Text("Старі PDF відкриваються як готові сторінки A4, оскільки вихідні знімки в попередніх версіях не зберігалися. Для надсилання можна створити окрему копію: початковий документ залишається окремо.")
                Text("Закриті ділянки під час експорту прибираються з самого зображення. OCR виконується після закриття даних. Вихідні знімки лишаються лише в приватній бібліотеці; меню «Поділитися» надсилає тільки готовий PDF.")
            }
            Section("Текст і якість") {
                Text("OCR доступне в інструментах редактора й збереженого документа. Для пошуку всередині PDF увімкніть «PDF із пошуком» у параметрах експорту. Розпізнавання не змінює видимий текст на скані й може помилятися.")
                Text("Компактний PDF зручний для надсилання; звичайний балансує якість і розмір; режим для друку зберігає найбільше доступних деталей. Точний розмір можна порахувати перед збереженням. Нові знімки зберігаються у вищій роздільності; уже втрачені деталі старих сканів не відновлюються.")
            }
            Section("Світло й засвіти") {
                Text("Нові звичайні документи отримують режим «Чистий документ»: він вирівнює фон і зменшує тіні. У редакторі є сила очищення, «Документ Ч/Б» та «Оригінал». Картки й паспортні скани з фотографіями автоматично не вибілюються. Попередні документи зберігають свою обробку.")
                Text("У меню порядку затисніть мініатюру й перетягніть її. Біля краю сітка прокручується. У книжечці пари перебудовуються автоматично. Зміни порядку зберігаються кнопкою «Створити PDF» або «Зберегти зміни».")
                Text("У редакторі кожного скану можна змінити експозицію, яскравість, контраст, світлі ділянки й тіні. Кнопка «Приглушити засвіти» застосовує початкову корекцію; її можна уточнити повзунками.")
                Text("Якщо деталі вже повністю вибілені на знімку, відновити їх фільтрами неможливо. Перезніміть сторінку без прямого відблиску. У вікні камери за потреби оберіть кольоровий режим без посиленого контрасту.")
            }
            Section("Зберігання") {
                Text("Бібліотека зберігається в контейнері застосунку із захистом файлів iOS. Автоматичне резервування бібліотеки в iCloud вимкнене. Для власної копії експортуйте PDF через «Поділитися».")
                Text("Видалення застосунку видалить його локальну бібліотеку. Зберігайте потрібні PDF у «Файлах».")
            }
            Section("Формат картки") {
                Text("A4: 210 × 297 мм. Розмір поля картки: 85,60 × 53,98 мм. Для друку зі збереженням розміру обирайте масштаб 100%.")
                Text("Краї картки потрібно обрізати перед компонуванням. Пропорції зображення зберігаються.")
            }
            Section("Імпорт PDF") {
                Text("PDF додається як зображення сторінок у нову скановану копію A4. Оригінальний файл не змінюється. Інтерактивні поля та текстовий шар у новій копії не зберігаються.")
            }
        }.scrollContentBackground(.hidden).scanPage().navigationTitle("Про застосунок").navigationBarTitleDisplayMode(.inline)
    }
}
