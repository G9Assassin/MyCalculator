import SwiftUI
import UIKit

struct ExportOptionsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    @State private var working = false
    @State private var bytes: Int?
    @State private var error: String?
    var body: some View {
        Form {
            if draft.mode == .document {
                Section("Орієнтація A4") {
                    Picker("Аркуш",selection: Binding(get: { draft.options.paperOrientation ?? .portrait },set: { draft.options.paperOrientation = $0 })) {
                        ForEach(PaperOrientation.allCases) { Text($0.title).tag($0) }
                    }.accessibilityIdentifier("paper-orientation")
                    Text("Автоматично: горизонтальний скан отримує альбомний A4, вертикальний — книжковий. В одному PDF можуть бути обидві орієнтації.").font(.caption).foregroundStyle(ScanTheme.muted)
                }
            }
            Section("Якість PDF") {
                Picker("Якість", selection: $draft.options.quality) { ForEach(ExportQuality.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier("export-quality")
                Text("Компактний — для надсилання. Звичайний — баланс деталей і розміру. Для друку — найбільше доступних деталей.").font(.caption).foregroundStyle(ScanTheme.muted)
            }
            Section("Текст у документі") {
                Toggle("PDF із пошуком (OCR)", isOn: $draft.options.searchable).accessibilityIdentifier("searchable-pdf")
                Text("Розпізнавання відбувається на iPhone після закриття даних. Зображення залишається видимим як скан, текст можна шукати й копіювати. Для великого документа потрібно більше часу.").font(.caption).foregroundStyle(ScanTheme.muted)
            }
            Section("Позначка копії") {
                TextField("Наприклад: Копія для…", text: $draft.options.watermark, axis: .vertical).lineLimit(1...3).accessibilityIdentifier("watermark-text")
                    .onChange(of: draft.options.watermark) { _, value in if value.count > 160 { draft.options.watermark = String(value.prefix(160)) } }
                Text("Позначка додається поверх зображень у PDF. Початкові знімки залишаються в приватній бібліотеці.").font(.caption).foregroundStyle(ScanTheme.muted)
            }
            Section("Розмір перед збереженням") {
                Button(working ? "Готую PDF…" : "Порахувати точний розмір") {
                    working = true
                    Task { defer { working = false }; do { bytes = try await draft.renderPDF().count } catch { self.error = error.localizedDescription } }
                }.disabled(draft.pages.isEmpty).accessibilityIdentifier("estimate-pdf")
                if let bytes { Label(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file), systemImage: "doc").accessibilityIdentifier("estimated-size") }
                Text("Розмір обчислюється для цих налаштувань. Зменшення файлу може погіршувати дрібний текст.").font(.caption).foregroundStyle(ScanTheme.muted)
            }
        }.disabled(working).overlay { if working { ProgressView().padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
            .onChange(of: draft.options) { _,_ in bytes = nil }
            .navigationTitle("Експорт PDF").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.disabled(working) } }
            .interactiveDismissDisabled(working)
            .alert("Не вдалося створити PDF", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
}

struct OCRTextView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    var pageIDs: Set<UUID>?
    @State private var text = ""
    @State private var working = true
    @State private var progress = ""
    @State private var error: String?
    @State private var ukrainian = false
    @State private var copied = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Label(ukrainian ? "Українська та англійська · на iPhone" : "Доступні системні мови · на iPhone", systemImage: "text.viewfinder")
                    .font(.caption).foregroundStyle(ScanTheme.muted)
                if working { ProgressView(progress).frame(maxWidth: .infinity).padding(.vertical, 25) }
                if let error { Text(error).foregroundStyle(.red) }
                if !text.isEmpty { Text(text).font(.body).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("ocr-result") }
                else if !working && error == nil { Text("Текст не знайдено. Перевірте різкість, освітлення та обрізання скану.").foregroundStyle(ScanTheme.muted) }
                Text("OCR може помилятися. Перевіряйте імена й числа перед використанням. Закриті ділянки не розпізнаються.").font(.caption).foregroundStyle(ScanTheme.muted)
            }.padding(20)
        }.scanPage().navigationTitle("Текст сканів").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрити") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(copied ? "Скопійовано" : "Копіювати") { UIPasteboard.general.string = text; copied = true }.disabled(text.isEmpty).accessibilityIdentifier("copy-ocr") }
            }
            .task {
                ukrainian = await Task.detached { OCRService.supportedLanguages().contains("uk-UA") }.value
                let pages = draft.pages.enumerated().filter { pageIDs == nil || pageIDs!.contains($0.element.id) }
                defer {
                    working = false
                    let args = ProcessInfo.processInfo.arguments
                    if args.contains("--snapshot"), let flag = args.firstIndex(of: "--screen"), args.indices.contains(flag + 1), args[flag + 1] == "ocr" { DemoScans.markSnapshotReady(screen: "ocr") }
                }
                do {
                    for (number, item) in pages.enumerated() {
                        guard !Task.isCancelled else { return }
                        progress = "Скан \(number + 1) із \(pages.count)"
                        let page = item.element
                        let result: OCRSnapshot
                        if let cached = page.ocr, cached.fingerprint == page.fingerprint, page.redactions.isEmpty { result = cached }
                        else { result = try await Task.detached { try OCRService.recognize(page) }.value }
                        guard !Task.isCancelled else { return }
                        if let i = draft.pages.firstIndex(where: { $0.id == page.id }), draft.pages[i].fingerprint == result.fingerprint { draft.pages[i].ocr = result }
                        let content = result.spans.map(\.text).joined(separator: "\n")
                        if !content.isEmpty { text += (text.isEmpty ? "" : "\n\n") + (pages.count > 1 ? "Скан №\(item.offset + 1)\n" : "") + content }
                    }
                } catch { self.error = error.localizedDescription }
            }
    }
}

struct BatchProfilesView: View {
    @EnvironmentObject private var library: ScanLibrary
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    @State private var selected = 0
    @State private var includeNew = true
    @State private var profileName = ""
    @State private var error: String?
    @State private var applied = false
    private var sample: DraftPage? { draft.pages.indices.contains(selected) ? draft.pages[selected] : draft.pages.first }
    init(draft: ScanDraft, selectedIndex: Int = 0) { self.draft = draft; _selected = State(initialValue: selectedIndex) }
    var body: some View {
        Form {
            if !draft.pages.isEmpty {
                Section("Скопіювати обробку зі скану") {
                    Picker("Скан", selection: $selected) { ForEach(Array(draft.pages.enumerated()), id: \.element.id) { i,_ in Text("Скан №\(i + 1)").tag(i) } }
                    if let sample { PageThumbnail(page: sample).frame(height: 150).frame(maxWidth: .infinity) }
                    Toggle("Також для наступних знімків", isOn: $includeNew)
                    Button("Застосувати до всіх сканів") {
                        if let sample { draft.apply(ToneProfile(title: "Обробка скану", filter: sample.filter, adjustments: sample.adjustments,cleanupStrength: sample.cleanupStrength), includeNew: includeNew); applied = true }
                    }.accessibilityIdentifier("batch-apply")
                    Text("Копіюються лише колір і корекція світла. Обрізання, порядок та закриті ділянки залишаються індивідуальними.").font(.caption).foregroundStyle(ScanTheme.muted)
                }
                Section("Зберегти власний профіль") {
                    TextField("Назва профілю", text: $profileName).accessibilityIdentifier("profile-name")
                    Button("Зберегти профіль") {
                        guard let sample else { return }
                        do { try library.saveProfile(ToneProfile(title: profileName, filter: sample.filter, adjustments: sample.adjustments,cleanupStrength: sample.cleanupStrength)); profileName = "" }
                        catch { self.error = error.localizedDescription }
                    }.disabled(profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityIdentifier("save-profile")
                }
            }
            Section("Профілі") {
                Button("Чистий документ") { apply(ToneProfile(title: "Чистий документ",filter: .cleanColor,adjustments: .identity)) }
                Button("Документ Ч/Б") { apply(ToneProfile(title: "Документ Ч/Б",filter: .cleanGray,adjustments: .identity)) }
                Button("Оригінал без корекції") { apply(ToneProfile(title: "Оригінал", filter: .original, adjustments: .identity)) }
                Button("Менше засвітів") { apply(ToneProfile(title: "Менше засвітів", filter: .original, adjustments: .reducedGlare)) }
                ForEach(library.profiles) { profile in
                    HStack {
                        Button(profile.title) { apply(profile) }
                        Spacer()
                        Menu { Button("Видалити профіль", role: .destructive) { do { try library.deleteProfile(profile.id) } catch { self.error = error.localizedDescription } } } label: { Image(systemName: "ellipsis") }
                    }
                }
                if draft.incomingProfile != nil { Button("Не застосовувати до нових знімків") { draft.incomingProfile = nil } }
            }
            if applied { Label("Обробку застосовано", systemImage: "checkmark.circle").foregroundStyle(.green).accessibilityIdentifier("batch-applied") }
        }.navigationTitle("Пакетна обробка").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .alert("Профіль", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func apply(_ profile: ToneProfile) { draft.apply(profile, includeNew: includeNew); applied = true }
}

struct PrivacyMaskView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    let pageID: UUID
    @State private var image: UIImage?
    @State private var start: CGPoint?
    @State private var current: UnitBox?
    private var index: Int? { draft.pages.firstIndex { $0.id == pageID } }
    var body: some View {
        VStack(spacing: 16) {
            Text("Проведіть пальцем по даних, які потрібно закрити. Можна додати кілька прямокутників.").font(.subheadline).foregroundStyle(ScanTheme.muted)
            GeometryReader { geo in
                if let image, let index {
                    let frame = PaperLayout.fit(image.size, inside: CGRect(origin: .zero, size: geo.size))
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: image).resizable().scaledToFit()
                        ForEach(Array(draft.pages[index].redactions.enumerated()), id: \.offset) { _,box in
                            let rect = box.rect(in: CGRect(origin: .zero, size: frame.size))
                            Rectangle().fill(.black).frame(width: rect.width, height: rect.height).position(x: rect.midX,y: rect.midY)
                        }
                        if let current { let rect = current.rect(in: CGRect(origin: .zero, size: frame.size)); Rectangle().fill(.black.opacity(0.7)).frame(width: rect.width,height: rect.height).position(x: rect.midX,y: rect.midY) }
                    }.frame(width: frame.width,height: frame.height).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            if start == nil { start = value.startLocation }
                            current = UnitBox.drag(from: start ?? value.startLocation, to: value.location, size: frame.size)
                        }.onEnded { _ in
                            if let current, draft.pages[index].redactions.count < 100 { draft.pages[index].redactions.append(current); draft.pages[index].ocr = nil }
                            start = nil; current = nil
                        }).offset(x: frame.minX,y: frame.minY).accessibilityIdentifier("privacy-canvas")
                } else { ProgressView().frame(maxWidth: .infinity,maxHeight: .infinity) }
            }
            if let index {
                HStack {
                    Button("Скасувати останню") { if !draft.pages[index].redactions.isEmpty { draft.pages[index].redactions.removeLast(); draft.pages[index].ocr = nil } }.disabled(draft.pages[index].redactions.isEmpty)
                    Spacer()
                    Button("Скинути всі", role: .destructive) { draft.pages[index].redactions = []; draft.pages[index].ocr = nil }.disabled(draft.pages[index].redactions.isEmpty)
                }.font(.caption)
            }
            Text("У PDF ділянки будуть закриті в самому зображенні, а не окремою плашкою. Початковий скан лишається приватним у застосунку.").font(.caption2).foregroundStyle(ScanTheme.muted)
        }.padding(20).scanPage().navigationTitle("Закрити дані").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .task { if let index { let page = draft.pages[index]; image = await Task.detached { page.unmaskedImage(limit: 1400) }.value } }
    }
}
