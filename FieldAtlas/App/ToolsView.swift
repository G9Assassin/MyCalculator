import SwiftUI
import UIKit

struct ToolsView: View {
    @State private var category: UnitCategory = .mass
    @State private var from: AtlasUnit = .grain
    @State private var to: AtlasUnit = .gram
    @State private var input = "40"
    @State private var copied = false
    @FocusState private var inputFocused: Bool
    private var result: Double? { AtlasNumber.parse(input).flatMap { AtlasUnit.convert($0, from: from, to: to) } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(title: "Точні перетворення")
                    Text("Зрозумілі одиниці.").font(.system(size: 32, weight: .semibold, design: .rounded)).tracking(-0.8)
                }
                Picker("Величина", selection: $category) { ForEach(UnitCategory.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                    .onChange(of: category) { _, new in from = new.units[0]; to = new.units[1]; input = new == .temperature ? "20" : "40" }
                VStack(alignment: .leading, spacing: 17) {
                    HStack {
                        Eyebrow(title: "Вхідне значення")
                        Spacer()
                        Picker("З одиниць", selection: $from) { ForEach(category.units) { Text($0.symbol).tag($0) } }.labelsHidden()
                    }
                    HStack {
                        TextField("0", text: $input).font(.system(size: 48, weight: .light, design: .rounded))
                            .keyboardType(.numbersAndPunctuation).focused($inputFocused).accessibilityIdentifier("converter-input")
                            .onChange(of: input) { _, _ in copied = false }
                        Button { input = ""; inputFocused = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(AtlasTheme.muted) }
                            .accessibilityLabel("Очистити значення").accessibilityIdentifier("converter-clear")
                    }
                }.atlasCard()
                HStack { Spacer(); Button { swap() } label: {
                    Image(systemName: "arrow.up.arrow.down").font(.title3).frame(width: 50, height: 50)
                        .background(AtlasTheme.raised, in: Circle())
                }.accessibilityLabel("Поміняти одиниці місцями"); Spacer() }.padding(.vertical, -12)
                VStack(alignment: .leading, spacing: 17) {
                    HStack {
                        Eyebrow(title: "Результат", color: AtlasTheme.mint)
                        Spacer()
                        Picker("В одиниці", selection: $to) { ForEach(category.units) { Text($0.symbol).tag($0) } }.labelsHidden()
                    }
                    Text(result.map { AtlasNumber.display($0, digits: 8) } ?? "—")
                        .font(.system(size: 43, weight: .medium, design: .rounded)).monospacedDigit()
                        .foregroundStyle(AtlasTheme.mint).lineLimit(1).minimumScaleFactor(0.45)
                        .accessibilityIdentifier("converter-result")
                    HStack {
                        Text(to.symbol).font(.subheadline).foregroundStyle(AtlasTheme.muted)
                        Spacer()
                        Button {
                            guard let result else { return }; UIPasteboard.general.string = AtlasNumber.display(result, digits: 8); copied = true
                        } label: { Label(copied ? "Скопійовано" : "Копіювати", systemImage: copied ? "checkmark" : "doc.on.doc").font(.caption) }.disabled(result == nil)
                    }
                }.padding(22).background(AtlasTheme.mint.opacity(0.055), in: RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(AtlasTheme.mint.opacity(0.2)))
                if result == nil {
                    Text(category == .temperature ? "Введіть скінченне число. Температура не може бути нижчою за абсолютний нуль." : "Введіть невід’ємне число. Можна використовувати кому або крапку.")
                        .font(.caption).foregroundStyle(AtlasTheme.amber)
                }
                SectionHeading(title: "Довідка")
                VStack(alignment: .leading, spacing: 12) {
                    reference("1 gr", "0,06479891 г")
                    Divider().overlay(AtlasTheme.border)
                    reference("1 дюйм", "25,4 мм")
                    Divider().overlay(AtlasTheme.border)
                    reference("0 °C", "32 °F")
                    SourceLink(title: "Стандарти одиниць NIST", address: "https://www.nist.gov/pml/special-publication-811")
                }.atlasCard()
                Text("Позначення gr означає грейн. Маса кулі та маса цілого набою — різні характеристики.")
                    .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.atlasPage().navigationTitle("Інструменти").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { NavigationLink { LibrarySettingsView() } label: { Image(systemName: "gearshape") } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Готово") { inputFocused = false } }
            }
    }
    private func reference(_ left: String, _ right: String) -> some View {
        HStack { Text(left).foregroundStyle(AtlasTheme.muted); Spacer(); Text(right).monospacedDigit() }.font(.subheadline)
    }
    private func swap() {
        if let result { input = String(result) }
        let old = from; from = to; to = old; copied = false
    }
}

struct LibrarySettingsView: View {
    @EnvironmentObject private var store: AtlasStore
    @State private var exporting = false
    @State private var importing = false
    @State private var document = AtlasDocument()
    @State private var pendingImport: Data?
    @State private var message: String?
    @State private var error: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    BarrelEmblem(size: 90)
                    Text("Field Atlas").font(.largeTitle.weight(.semibold))
                    Text("Особиста бібліотека характеристик").font(.subheadline).foregroundStyle(AtlasTheme.muted)
                    AtlasBadge(text: "ВЕРСІЯ 1.0 · OFFLINE")
                }.frame(maxWidth: .infinity, alignment: .leading).atlasCard()
                SectionHeading(title: "Ваша бібліотека")
                VStack(alignment: .leading, spacing: 14) {
                    Text("Профілі та власні записи зберігаються на цьому iPhone. Експортуйте JSON, щоб мати окрему резервну копію.")
                        .font(.subheadline).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
                    Button { export() } label: { Label("Експортувати бібліотеку", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8) }
                    Divider().overlay(AtlasTheme.border)
                    Button { importing = true } label: { Label("Імпортувати JSON", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8) }
                }.atlasCard()
                SectionHeading(title: "Джерела та терміни")
                VStack(alignment: .leading, spacing: 11) {
                    SourceLink(title: "SAAMI · технічні стандарти", address: "https://saami.org/technical-information/")
                    SourceLink(title: "C.I.P. · довідкові таблиці", address: "https://www.cip-bobp.org/en/tdcc")
                    SourceLink(title: "NIST · одиниці вимірювання", address: "https://www.nist.gov/pml/special-publication-811")
                }.atlasCard()
                glossary("Матеріал і покриття", "Нержавіюча сталь описує матеріал ствола. Хромування описує покриття каналу. Ці дані зберігаються окремо.")
                glossary("Твіст", "Крок нарізів записується як 1 : N. У полі цього застосунку N вказується в дюймах на один оберт.")
                glossary("Позначення джерел", "«За каталогом» — дані з указаного видання. «Власний запис» — доданий або скопійований вами запис. Порожні характеристики залишаються невідомими.")
                Text("Застосунок призначений для обліку характеристик. Сумісність перевіряйте за документацією виробника конкретної модифікації.")
                    .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.atlasPage().navigationTitle("Бібліотека").navigationBarTitleDisplayMode(.inline)
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "FieldAtlas-library") { result in
                switch result { case .success: message = "Бібліотеку експортовано."; case .failure(let e): error = e.localizedDescription }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get(); let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                    guard ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= ArchiveCodec.maximumBytes else { throw AtlasError.invalid("Файл перевищує 2 МБ.") }
                    let data = try Data(contentsOf: url); _ = try ArchiveCodec.decode(data); pendingImport = data
                } catch { self.error = "Імпорт не виконано: \(error.localizedDescription)" }
            }
            .confirmationDialog("Замінити поточну бібліотеку?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
                Button("Замінити бібліотеку", role: .destructive) {
                    if let data = pendingImport {
                        if store.importArchive(data) { message = "Бібліотеку імпортовано." } else { error = store.error; store.error = nil }
                    }; pendingImport = nil
                }
                Button("Скасувати", role: .cancel) { pendingImport = nil }
            } message: { Text("Спочатку експортуйте поточну бібліотеку, якщо хочете залишити її окрему копію.") }
            .alert(error == nil ? "Готово" : "Потрібна увага", isPresented: Binding(get: { error != nil || message != nil }, set: { if !$0 { error = nil; message = nil } })) {
                Button("Зрозуміло", role: .cancel) { error = nil; message = nil }
            } message: { Text(error ?? message ?? "") }
    }
    private func glossary(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 9) { Text(title).font(.subheadline.weight(.semibold)); Text(text).font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(4) }.frame(maxWidth: .infinity, alignment: .leading).atlasCard()
    }
    private func export() {
        do { document = AtlasDocument(data: try ArchiveCodec.encode(store.archive)); exporting = true }
        catch { self.error = error.localizedDescription }
    }
}
