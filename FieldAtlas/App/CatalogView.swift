import SwiftUI

struct CatalogView: View {
    @EnvironmentObject private var store: AtlasStore
    @State private var kind: EntryKind
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var creating = false
    init(initialKind: EntryKind = .rifle) { _kind = State(initialValue: initialKind) }
    private var filtered: [CatalogEntry] {
        store.entries(kind).filter {
            (!favoritesOnly || store.isFavorite($0.id)) &&
            (search.isEmpty || $0.searchText.localizedCaseInsensitiveContains(search))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(title: "Бібліотека характеристик")
                    Text("Знайдіть своє.").font(.system(size: 32, weight: .semibold, design: .rounded)).tracking(-0.8)
                }
                Picker("Категорія", selection: $kind) { ForEach(EntryKind.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).accessibilityIdentifier("catalog-kind")
                HStack {
                    Text("\(filtered.count) записів").font(.caption.monospaced()).foregroundStyle(AtlasTheme.muted)
                    Spacer()
                    Button { favoritesOnly.toggle() } label: {
                        Label("Обране", systemImage: favoritesOnly ? "bookmark.fill" : "bookmark")
                            .font(.caption.weight(.medium)).foregroundStyle(favoritesOnly ? AtlasTheme.mint : AtlasTheme.muted)
                    }.accessibilityIdentifier("favorites-filter")
                }
                if filtered.isEmpty {
                    AtlasEmpty(symbol: "magnifyingglass", title: "Записів не знайдено", subtitle: "Змініть пошук або додайте власний запис кнопкою +.")
                } else {
                    LazyVStack(spacing: 11) {
                        ForEach(filtered) { entry in
                            NavigationLink { EntryDetailView(entryID: entry.id) } label: { EntryRow(entry: entry) }.buttonStyle(.plain)
                        }
                    }
                }
                Text("Каталог містить конкретні модифікації. Перевіряйте маркування та документацію саме свого виробу.")
                    .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.atlasPage().navigationTitle("Каталог").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Виробник, модель, позначення")
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }.accessibilityLabel("Додати запис")
            } }
            .sheet(isPresented: $creating) { NavigationStack { EntryEditor(entry: CatalogEntry(kind: kind)) } }
    }
}

struct EntryDetailView: View {
    @EnvironmentObject private var store: AtlasStore
    let entryID: String
    @State private var editing: CatalogEntry?
    var body: some View {
        Group {
            if let e = store.entry(entryID) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack { Eyebrow(title: e.manufacturer, color: AtlasTheme.mint); Spacer()
                                AtlasBadge(text: e.isCustom ? "ВЛАСНИЙ ЗАПИС" : "ЗА КАТАЛОГОМ", color: e.isCustom ? AtlasTheme.amber : AtlasTheme.mint) }
                            Image(systemName: e.kind.symbol).font(.system(size: 42, weight: .ultraLight))
                                .foregroundStyle(AtlasTheme.mint).padding(.vertical, 8)
                            Text(e.name).font(.system(size: 32, weight: .semibold, design: .rounded)).tracking(-1)
                            Text(e.designation).font(.subheadline).foregroundStyle(AtlasTheme.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading).atlasCard()
                        SectionHeading(title: "Характеристики")
                        VStack(spacing: 1) {
                            if e.kind == .rifle {
                                DetailLine(label: "Довжина ствола", value: measure(e.barrelLengthMM, "мм"))
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "Твіст", value: e.twistInches.map { "1:\(AtlasNumber.display($0)) дюйм" } ?? "Не вказано")
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "Матеріал", value: e.material)
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "Покриття каналу", value: e.coating)
                            } else {
                                DetailLine(label: "Маса кулі", value: measure(e.massGrains, "gr"))
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "У грамах", value: e.massGrains.map { AtlasNumber.display(AtlasUnit.convert($0, from: .grain, to: .gram), digits: 5) + " г" } ?? "Не вказано")
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "Діаметр кулі", value: measure(e.diameterInches, "дюйм"))
                                Divider().overlay(AtlasTheme.border)
                                DetailLine(label: "Конструкція", value: e.construction)
                            }
                        }.atlasCard()
                        if !e.note.isEmpty { Text(e.note).font(.subheadline).foregroundStyle(AtlasTheme.muted).lineSpacing(5).atlasCard() }
                        VStack(alignment: .leading, spacing: 10) {
                            Eyebrow(title: "Походження даних")
                            Text(e.sourceTitle).font(.subheadline.weight(.medium))
                            if !e.sourceDate.isEmpty { Text("Перевірено: \(e.sourceDate)").font(.caption).foregroundStyle(AtlasTheme.muted) }
                            SourceLink(title: "Відкрити джерело", address: e.sourceURL)
                        }.atlasCard()
                        PrimaryButton(title: e.isCustom ? "Редагувати запис" : "Створити власну копію", symbol: "square.and.pencil") {
                            var copy = e
                            if !e.isCustom { copy.id = UUID().uuidString; copy.isCustom = true; copy.name += " · копія" }
                            editing = copy
                        }
                    }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }
            } else { AtlasEmpty(symbol: "questionmark.folder", title: "Запис недоступний", subtitle: "Бібліотека могла змінитися після імпорту.") }
        }.atlasPage().navigationTitle("Деталі").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Button { store.toggleFavorite(entryID) } label: { Image(systemName: store.isFavorite(entryID) ? "bookmark.fill" : "bookmark") }
                    .accessibilityLabel(store.isFavorite(entryID) ? "Видалити з обраного" : "Додати до обраного")
            } }
            .sheet(item: $editing) { entry in NavigationStack { EntryEditor(entry: entry) } }
    }
    private func measure(_ number: Double?, _ unit: String) -> String { number.map { AtlasNumber.display($0) + " " + unit } ?? "Не вказано" }
}

struct EntryEditor: View {
    @EnvironmentObject private var store: AtlasStore
    @Environment(\.dismiss) private var dismiss
    @State private var entry: CatalogEntry
    @State private var length: String
    @State private var twist: String
    @State private var mass: String
    @State private var diameter: String
    @State private var error: String?
    init(entry: CatalogEntry) {
        _entry = State(initialValue: entry); _length = State(initialValue: AtlasNumber.edit(entry.barrelLengthMM))
        _twist = State(initialValue: AtlasNumber.edit(entry.twistInches)); _mass = State(initialValue: AtlasNumber.edit(entry.massGrains))
        _diameter = State(initialValue: AtlasNumber.edit(entry.diameterInches))
    }
    private var valid: Bool {
        !entry.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (entry.kind == .rifle ? [length, twist] : [mass, diameter]).allSatisfy { $0.isEmpty || (AtlasNumber.parse($0).map { $0 > 0 } ?? false) }
    }
    var body: some View {
        Form {
            Section("Основне") {
                Picker("Категорія", selection: $entry.kind) { ForEach(EntryKind.allCases) { Text($0.singular).tag($0) } }
                TextField("Назва моделі *", text: $entry.name).accessibilityIdentifier("entry-name")
                TextField("Виробник", text: $entry.manufacturer)
                TextField(entry.kind == .bullet ? "Позначення калібру кулі" : "Позначення набою / патронника", text: $entry.designation)
            }
            if entry.kind == .rifle {
                Section("Ствол") {
                    TextField("Довжина, мм", text: $length).keyboardType(.decimalPad)
                    TextField("Твіст 1 : … дюйм", text: $twist).keyboardType(.decimalPad)
                    TextField("Матеріал", text: $entry.material)
                    TextField("Покриття каналу", text: $entry.coating)
                }
            } else {
                Section("Куля") {
                    TextField("Маса кулі, gr", text: $mass).keyboardType(.decimalPad)
                    TextField("Діаметр, дюйм", text: $diameter).keyboardType(.decimalPad)
                    TextField("Конструкція / позначення", text: $entry.construction)
                }
            }
            Section("Джерело") {
                TextField("Назва джерела", text: $entry.sourceTitle)
                TextField("https://…", text: $entry.sourceURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Дата перевірки", text: $entry.sourceDate)
            }
            Section("Примітки") { TextField("Додаткова інформація", text: $entry.note, axis: .vertical).lineLimit(3...6) }
            if !valid { Text("Вкажіть назву. Числові поля можна залишити порожніми або заповнити додатними числами.").font(.caption).foregroundStyle(AtlasTheme.amber) }
        }.scrollContentBackground(.hidden).atlasPage().navigationTitle("Власний запис").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Зберегти") { save() }.disabled(!valid) }
            }
            .alert("Не вдалося зберегти", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func save() {
        entry.barrelLengthMM = entry.kind == .rifle ? AtlasNumber.parse(length) : nil
        entry.twistInches = entry.kind == .rifle ? AtlasNumber.parse(twist) : nil
        entry.massGrains = entry.kind == .rifle ? nil : AtlasNumber.parse(mass)
        entry.diameterInches = entry.kind == .rifle ? nil : AtlasNumber.parse(diameter)
        entry.isCustom = true
        if store.save(entry) { dismiss() } else { error = store.error; store.error = nil }
    }
}
