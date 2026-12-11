import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AtlasStore
    @Binding var tab: AtlasTab
    @State private var creating = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                HStack {
                    VStack(alignment: .leading, spacing: 9) {
                        Eyebrow(title: "Ваша особиста бібліотека")
                        Text("Усе на своєму\nмісці.").font(.system(size: 35, weight: .semibold, design: .rounded)).tracking(-1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "square.stack.3d.up.fill").font(.title3).foregroundStyle(AtlasTheme.mint)
                        .frame(width: 48, height: 48).background(AtlasTheme.raised, in: RoundedRectangle(cornerRadius: 16))
                }.padding(.top, 8)
                hero
                HStack(spacing: 10) {
                    summary(value: "\(store.entries.count)", label: "записів", symbol: "books.vertical")
                    summary(value: "\(store.profiles.count)", label: "профілів", symbol: "square.stack.3d.up")
                    summary(value: "\(store.archive.favoriteIDs.count)", label: "обраних", symbol: "bookmark")
                }
                SectionHeading(title: "Ваша колекція", detail: "03 КАТЕГОРІЇ")
                VStack(spacing: 10) {
                    ForEach(EntryKind.allCases) { kind in
                        NavigationLink { CatalogView(initialKind: kind) } label: {
                            HStack(spacing: 16) {
                                Image(systemName: kind.symbol).font(.title3).foregroundStyle(AtlasTheme.mint).frame(width: 28)
                                Text(kind.title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                Spacer()
                                Text(String(format: "%02d", store.entries(kind).count)).font(.caption.monospaced()).foregroundStyle(AtlasTheme.muted)
                                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(AtlasTheme.muted)
                            }.atlasCard(padding: 18)
                        }.buttonStyle(.plain)
                    }
                }
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "checkmark.seal").foregroundStyle(AtlasTheme.amber).font(.title2)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Характеристики з джерелами").font(.subheadline.weight(.semibold))
                        Text("Заводські дані, власні записи та невідомі значення мають окремі позначки.")
                            .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
                    }
                }.atlasCard()
            }.padding(20).frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
        }.atlasPage().navigationTitle("FIELD ATLAS").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { LibrarySettingsView() } label: { Image(systemName: "gearshape") } } }
            .sheet(isPresented: $creating) { NavigationStack { ProfileEditor(profile: EquipmentProfile()) } }
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Eyebrow(title: "Активний профіль", color: AtlasTheme.mint); Spacer(); AtlasBadge(text: "НА ПРИСТРОЇ") }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.activeProfile?.name ?? "Ваша колекція\nпочинається тут")
                        .font(.system(size: 25, weight: .semibold, design: .rounded)).lineLimit(3).minimumScaleFactor(0.8)
                    Text(store.entry(store.activeProfile?.rifleID)?.name ?? "Зберіть характеристики в одному профілі")
                        .font(.caption).foregroundStyle(AtlasTheme.muted).lineSpacing(3)
                }.frame(maxWidth: .infinity, alignment: .leading)
                BarrelEmblem(size: 116)
            }
            if let p = store.activeProfile {
                HStack {
                    Metric(label: "Ствол", value: p.barrelLengthMM.map { AtlasNumber.display($0, digits: 1) } ?? "—", unit: "мм")
                    Rectangle().fill(AtlasTheme.border).frame(width: 1, height: 35).padding(.horizontal, 10)
                    Metric(label: "Твіст", value: p.twistInches.map { "1:\(AtlasNumber.display($0))" } ?? "—", unit: "дюйм")
                }
                Button { tab = .profiles } label: { Label("Відкрити профіль", systemImage: "arrow.right").frame(maxWidth: .infinity).padding(14) }
                    .font(.subheadline.weight(.semibold)).buttonStyle(.plain)
                    .background(AtlasTheme.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(AtlasTheme.mint)
            } else {
                PrimaryButton(title: "Створити перший профіль") { creating = true }.accessibilityIdentifier("create-first-profile")
            }
        }.padding(22).background {
            RoundedRectangle(cornerRadius: 27).fill(LinearGradient(colors: [Color(red: 0.08, green: 0.16, blue: 0.15), AtlasTheme.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
        }.overlay(RoundedRectangle(cornerRadius: 27).strokeBorder(AtlasTheme.mint.opacity(0.16)))
    }
    private func summary(value: String, label: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).font(.caption).foregroundStyle(AtlasTheme.muted)
            Text(value).font(.system(size: 25, weight: .medium, design: .rounded)).foregroundStyle(.white)
            Text(label).font(.caption2).foregroundStyle(AtlasTheme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).atlasCard(padding: 15)
    }
}
