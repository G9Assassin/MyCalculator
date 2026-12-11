import SwiftUI

@main
struct FieldAtlasApp: App {
    @StateObject private var store = AtlasStore(snapshotMode: ProcessInfo.processInfo.arguments.contains("--snapshot"))
    var body: some Scene {
        WindowGroup {
            AtlasRoot().environmentObject(store).preferredColorScheme(.dark).tint(AtlasTheme.mint)
                .alert("Потрібна увага", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
                    Button("Зрозуміло", role: .cancel) { store.error = nil }
                } message: { Text(store.error ?? "") }
        }
    }
}

enum AtlasTab: String, CaseIterable {
    case home, catalog, profiles, tools
    var title: String {
        switch self { case .home: return "Огляд"; case .catalog: return "Каталог"; case .profiles: return "Профілі"; case .tools: return "Інструменти" }
    }
    var symbol: String {
        switch self { case .home: return "square.grid.2x2"; case .catalog: return "books.vertical"
        case .profiles: return "square.stack.3d.up"; case .tools: return "slider.horizontal.3" }
    }
}

struct AtlasRoot: View {
    @State private var tab: AtlasTab = {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--tab"), args.indices.contains(index + 1) { return AtlasTab(rawValue: args[index + 1]) ?? .home }
        return .home
    }()
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView(tab: $tab) }.tag(AtlasTab.home)
            NavigationStack { CatalogView() }.tag(AtlasTab.catalog)
            NavigationStack { ProfilesView() }.tag(AtlasTab.profiles)
            NavigationStack { ToolsView() }.tag(AtlasTab.tools)
        }.toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(AtlasTab.allCases, id: \.self) { item in
                        Button { tab = item } label: {
                            VStack(spacing: 6) {
                                Image(systemName: item.symbol).font(.system(size: 19, weight: tab == item ? .semibold : .regular))
                                Text(item.title).font(.system(size: 10, weight: .medium))
                            }.frame(maxWidth: .infinity).frame(minHeight: 53)
                                .foregroundStyle(tab == item ? AtlasTheme.mint : AtlasTheme.muted)
                        }.buttonStyle(.plain).accessibilityIdentifier("tab-\(item.rawValue)")
                            .accessibilityAddTraits(tab == item ? .isSelected : [])
                    }
                }.padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 5)
                    .background(AtlasTheme.background.opacity(0.98))
                    .overlay(alignment: .top) { Rectangle().fill(AtlasTheme.border).frame(height: 1) }
            }.sensoryFeedback(.selection, trigger: tab)
    }
}
