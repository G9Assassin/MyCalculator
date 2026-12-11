import SwiftUI

struct ProfilesView: View {
    @EnvironmentObject private var store: AtlasStore
    @State private var editing: EquipmentProfile?
    @State private var deleting: EquipmentProfile?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(title: "Особисті конфігурації")
                    Text("Ваші профілі.").font(.system(size: 32, weight: .semibold, design: .rounded)).tracking(-0.8)
                }
                if store.profiles.isEmpty {
                    AtlasEmpty(symbol: "square.stack.3d.up", title: "Місце для вашого профілю", subtitle: "Оберіть записи з каталогу та збережіть характеристики ствола.")
                }
                ForEach(store.profiles) { profile in
                    NavigationLink { ProfileDetailView(profileID: profile.id) } label: {
                        VStack(alignment: .leading, spacing: 17) {
                            HStack {
                                Eyebrow(title: "Профіль \(String(profile.id.prefix(4)).uppercased())")
                                Spacer()
                                if profile.id == store.archive.activeProfileID { AtlasBadge(text: "АКТИВНИЙ") }
                            }
                            Text(profile.name).font(.title2.weight(.semibold)).foregroundStyle(.white)
                            Text(store.entry(profile.rifleID)?.name ?? "Карабін не вибрано").font(.subheadline).foregroundStyle(AtlasTheme.muted)
                            HStack {
                                Label("\(profile.filledCount) / 7 полів", systemImage: "square.grid.2x2").font(.caption)
                                Spacer(); Image(systemName: "arrow.up.right")
                            }.foregroundStyle(AtlasTheme.mint)
                        }.atlasCard()
                    }.buttonStyle(.plain).contextMenu {
                        Button("Зробити активним", systemImage: "checkmark.circle") { store.activate(profile) }
                        Button("Редагувати", systemImage: "square.and.pencil") { editing = profile }
                        Button("Видалити", systemImage: "trash", role: .destructive) { deleting = profile }
                    }
                }
                PrimaryButton(title: "Новий профіль") { editing = EquipmentProfile() }.accessibilityIdentifier("new-profile")
                Text("Поєднання записів у профілі слугує обліку. Воно не є підтвердженням сумісності компонентів.")
                    .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.atlasPage().navigationTitle("Профілі").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { profile in NavigationStack { ProfileEditor(profile: profile) } }
            .confirmationDialog("Видалити цей профіль?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Видалити профіль", role: .destructive) { if let p = deleting { store.delete(p) }; deleting = nil }
                Button("Скасувати", role: .cancel) { deleting = nil }
            }
    }
}

struct ProfileDetailView: View {
    @EnvironmentObject private var store: AtlasStore
    @Environment(\.dismiss) private var dismiss
    let profileID: String
    @State private var editing: EquipmentProfile?
    @State private var deleteConfirm = false
    private var profile: EquipmentProfile? { store.profiles.first { $0.id == profileID } }
    var body: some View {
        Group {
            if let p = profile {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack { Eyebrow(title: "Довідковий профіль"); Spacer(); Image(systemName: "square.stack.3d.up").foregroundStyle(AtlasTheme.mint) }
                            Text(p.name).font(.system(size: 32, weight: .semibold, design: .rounded))
                            HStack {
                                Metric(label: "Довжина ствола", value: p.barrelLengthMM.map { AtlasNumber.display($0) } ?? "—", unit: "мм")
                                Metric(label: "Крок нарізів", value: p.twistInches.map { "1:\(AtlasNumber.display($0))" } ?? "—", unit: "дюйм")
                            }
                            ProgressView(value: Double(p.filledCount), total: 7).tint(AtlasTheme.mint)
                            Text("Заповнено \(p.filledCount) із 7 характеристик").font(.caption).foregroundStyle(AtlasTheme.muted)
                        }.atlasCard()
                        SectionHeading(title: "Записи профілю")
                        selection("Карабін", id: p.rifleID, symbol: "viewfinder")
                        selection("Куля", id: p.bulletID, symbol: "capsule.portrait")
                        selection("Заводський набій", id: p.cartridgeID, symbol: "shippingbox")
                        VStack(spacing: 0) {
                            DetailLine(label: "Матеріал ствола", value: p.material)
                            Divider().overlay(AtlasTheme.border)
                            DetailLine(label: "Покриття каналу", value: p.coating)
                        }.atlasCard()
                        if !p.notes.isEmpty { Text(p.notes).font(.subheadline).foregroundStyle(AtlasTheme.muted).lineSpacing(4).atlasCard() }
                        PrimaryButton(title: "Редагувати профіль", symbol: "square.and.pencil") { editing = p }
                        Button { store.activate(p) } label: {
                            Label(p.id == store.archive.activeProfileID ? "Активний профіль" : "Зробити активним", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity).padding(12)
                        }.disabled(p.id == store.archive.activeProfileID)
                        Button("Видалити профіль", role: .destructive) { deleteConfirm = true }.frame(maxWidth: .infinity).padding(.bottom, 10)
                    }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
                }
            } else { AtlasEmpty(symbol: "square.stack.3d.up", title: "Профіль недоступний", subtitle: "Поверніться до списку профілів.") }
        }.atlasPage().navigationTitle("Профіль").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { p in NavigationStack { ProfileEditor(profile: p) } }
            .confirmationDialog("Видалити профіль?", isPresented: $deleteConfirm, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { if let p = profile { store.delete(p); dismiss() } }
            }
    }
    @ViewBuilder private func selection(_ label: String, id: String?, symbol: String) -> some View {
        if let entry = store.entry(id) {
            VStack(alignment: .leading, spacing: 9) {
                Eyebrow(title: label)
                NavigationLink { EntryDetailView(entryID: entry.id) } label: { EntryRow(entry: entry) }.buttonStyle(.plain)
            }
        } else {
            Label("\(label): не вибрано", systemImage: symbol).font(.subheadline).foregroundStyle(AtlasTheme.muted)
                .frame(maxWidth: .infinity, alignment: .leading).atlasCard()
        }
    }
}

private struct SelectionRequest: Identifiable { let kind: EntryKind; var id: String { kind.rawValue } }

struct ProfileEditor: View {
    @EnvironmentObject private var store: AtlasStore
    @Environment(\.dismiss) private var dismiss
    @State private var profile: EquipmentProfile
    @State private var length: String
    @State private var twist: String
    @State private var selection: SelectionRequest?
    @State private var error: String?
    init(profile: EquipmentProfile) {
        _profile = State(initialValue: profile)
        _length = State(initialValue: AtlasNumber.edit(profile.barrelLengthMM))
        _twist = State(initialValue: AtlasNumber.edit(profile.twistInches))
    }
    private var valid: Bool {
        !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        [length, twist].allSatisfy { $0.isEmpty || (AtlasNumber.parse($0).map { $0 > 0 } ?? false) }
    }
    var body: some View {
        Form {
            Section("Назва") { TextField("Наприклад, Мій карабін", text: $profile.name).accessibilityIdentifier("profile-name") }
            Section {
                chooseRow(.rifle, id: profile.rifleID)
                chooseRow(.bullet, id: profile.bulletID)
                chooseRow(.cartridge, id: profile.cartridgeID)
            } header: { Text("Записи каталогу") } footer: { Text("Куля й заводський набій — незалежні довідкові записи. Вибір не підтверджує сумісність.") }
            Section {
                TextField("Довжина, мм", text: $length).keyboardType(.decimalPad)
                TextField("Твіст 1 : … дюйм", text: $twist).keyboardType(.decimalPad)
                Picker("Матеріал", selection: $profile.material) {
                    ForEach(options(["Не вказано", "Нержавіюча сталь", "Легована сталь", "Сталь"], current: profile.material), id: \.self) { Text($0).tag($0) }
                }
                Picker("Покриття каналу", selection: $profile.coating) {
                    ForEach(options(["Не вказано", "Без покриття", "Хромування", "Азотування"], current: profile.coating), id: \.self) { Text($0).tag($0) }
                }
            } header: { Text("Ствол") } footer: { Text("Під час вибору карабіна копіюються дані його модифікації. Власні уточнення зберігаються лише в цьому профілі.") }
            Section("Примітки") { TextField("Характеристики, джерело уточнень…", text: $profile.notes, axis: .vertical).lineLimit(3...6) }
            if !valid { Text("Вкажіть назву. Для розмірів використовуйте додатні числа або залиште поля порожніми.").font(.caption).foregroundStyle(AtlasTheme.amber) }
        }.scrollContentBackground(.hidden).atlasPage().navigationTitle("Редактор профілю").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Зберегти") {
                    profile.barrelLengthMM = AtlasNumber.parse(length); profile.twistInches = AtlasNumber.parse(twist)
                    if store.save(profile) { dismiss() } else { error = store.error; store.error = nil }
                }.disabled(!valid).accessibilityIdentifier("save-profile") }
            }
            .sheet(item: $selection) { request in
                NavigationStack { EntrySelectionView(kind: request.kind, selectedID: selectedID(request.kind)) { e in
                    switch request.kind {
                    case .rifle:
                        profile.rifleID = e?.id; length = AtlasNumber.edit(e?.barrelLengthMM); twist = AtlasNumber.edit(e?.twistInches)
                        profile.material = e?.material ?? "Не вказано"; profile.coating = e?.coating ?? "Не вказано"
                    case .bullet: profile.bulletID = e?.id
                    case .cartridge: profile.cartridgeID = e?.id
                    }
                } }
            }
            .alert("Не вдалося зберегти", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("Зрозуміло", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private func options(_ values: [String], current: String) -> [String] { values.contains(current) ? values : values + [current] }
    private func selectedID(_ kind: EntryKind) -> String? {
        switch kind { case .rifle: return profile.rifleID; case .bullet: return profile.bulletID; case .cartridge: return profile.cartridgeID }
    }
    private func chooseRow(_ kind: EntryKind, id: String?) -> some View {
        Button { selection = SelectionRequest(kind: kind) } label: {
            HStack {
                Label(kind.singular, systemImage: kind.symbol).foregroundStyle(.white)
                Spacer()
                Text(store.entry(id)?.name ?? "Вибрати").font(.subheadline).foregroundStyle(AtlasTheme.mint).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(AtlasTheme.muted)
            }.padding(.vertical, 4)
        }.accessibilityIdentifier("select-\(kind.rawValue)")
    }
}

struct EntrySelectionView: View {
    @EnvironmentObject private var store: AtlasStore
    @Environment(\.dismiss) private var dismiss
    let kind: EntryKind
    let selectedID: String?
    let onSelect: (CatalogEntry?) -> Void
    @State private var search = ""
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                Button("Залишити без вибору") { onSelect(nil); dismiss() }.padding(.vertical, 10)
                ForEach(store.entries(kind).filter { search.isEmpty || $0.searchText.localizedCaseInsensitiveContains(search) }) { entry in
                    Button { onSelect(entry); dismiss() } label: { EntryRow(entry: entry, selected: entry.id == selectedID) }.buttonStyle(.plain)
                }
            }.padding(20)
        }.atlasPage().navigationTitle(kind.title).navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Знайти запис")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрити") { dismiss() } } }
    }
}
