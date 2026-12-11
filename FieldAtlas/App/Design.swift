import SwiftUI

enum AtlasTheme {
    static let background = Color(red: 0.035, green: 0.052, blue: 0.065)
    static let surface = Color(red: 0.075, green: 0.095, blue: 0.11)
    static let raised = Color(red: 0.105, green: 0.13, blue: 0.145)
    static let mint = Color(red: 0.51, green: 0.89, blue: 0.75)
    static let amber = Color(red: 0.95, green: 0.72, blue: 0.39)
    static let muted = Color(red: 0.57, green: 0.64, blue: 0.68)
    static let border = Color.white.opacity(0.075)
}

extension View {
    func atlasCard(padding: CGFloat = 20) -> some View {
        self.padding(padding).background(AtlasTheme.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(AtlasTheme.border))
    }
    func atlasPage() -> some View {
        self.background(AtlasTheme.background).toolbarBackground(AtlasTheme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

struct Eyebrow: View {
    let title: String
    var color: Color = AtlasTheme.muted
    var body: some View {
        Text(title.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(2).foregroundStyle(color)
    }
}

struct AtlasBadge: View {
    let text: String
    var color: Color = AtlasTheme.mint
    var body: some View {
        HStack(spacing: 5) { Circle().fill(color).frame(width: 4, height: 4); Text(text).font(.caption2.weight(.semibold)) }
            .foregroundStyle(color).padding(.horizontal, 9).padding(.vertical, 6)
            .background(color.opacity(0.1), in: Capsule())
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(.white)
            Spacer()
            if let detail { Text(detail).font(.caption.monospaced()).foregroundStyle(AtlasTheme.muted) }
        }
    }
}

struct Metric: View {
    let label: String
    let value: String
    var unit: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.caption).foregroundStyle(AtlasTheme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 25, weight: .medium, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(.caption).foregroundStyle(AtlasTheme.muted)
            }.foregroundStyle(.white)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DetailLine: View {
    let label: String
    let value: String
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(label).foregroundStyle(AtlasTheme.muted)
            Spacer(minLength: 4)
            Text(value.isEmpty ? "Не вказано" : value).multilineTextAlignment(.trailing).foregroundStyle(.white)
        }.font(.subheadline).padding(.vertical, 7)
    }
}

struct BarrelEmblem: View {
    var size: CGFloat = 138
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [AtlasTheme.mint.opacity(0.15), .clear], center: .center,
                                         startRadius: 0, endRadius: size / 2))
            Circle().stroke(AtlasTheme.mint.opacity(0.1), lineWidth: 1).padding(3)
            Circle().stroke(AtlasTheme.mint.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [1, 7])).padding(15)
            Circle().stroke(LinearGradient(colors: [Color.white.opacity(0.3), AtlasTheme.mint.opacity(0.03),
                                                    AtlasTheme.mint.opacity(0.6)], startPoint: .topLeading,
                                           endPoint: .bottomTrailing), lineWidth: 12).padding(31)
            Circle().fill(AtlasTheme.background).padding(40)
            Image(systemName: "square.stack.3d.up").font(.system(size: size * 0.19, weight: .light))
                .foregroundStyle(AtlasTheme.mint)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct EntryRow: View {
    let entry: CatalogEntry
    var selected = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: entry.kind.symbol).font(.title3.weight(.light)).foregroundStyle(AtlasTheme.mint)
                .frame(width: 48, height: 54).background(AtlasTheme.mint.opacity(0.07), in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.manufacturer.uppercased()).font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1.5).foregroundStyle(AtlasTheme.muted)
                Text(entry.name).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
                Text(entry.designation.isEmpty ? entry.kind.singular : entry.designation)
                    .font(.caption).foregroundStyle(AtlasTheme.muted)
            }
            Spacer(minLength: 4)
            Image(systemName: selected ? "checkmark.circle.fill" : "chevron.right")
                .font(.caption.weight(.semibold)).foregroundStyle(selected ? AtlasTheme.mint : AtlasTheme.muted)
        }.padding(15).background(AtlasTheme.surface, in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(selected ? AtlasTheme.mint.opacity(0.45) : AtlasTheme.border))
            .contentShape(RoundedRectangle(cornerRadius: 21))
    }
}

struct AtlasEmpty: View {
    let symbol: String
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(AtlasTheme.mint)
                .padding(24).background(AtlasTheme.mint.opacity(0.07), in: Circle())
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(.white)
            Text(subtitle).font(.subheadline).foregroundStyle(AtlasTheme.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 35).padding(.horizontal, 15)
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol: String = "plus"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity).padding(.vertical, 16)
        }.buttonStyle(.plain).foregroundStyle(AtlasTheme.background)
            .background(AtlasTheme.mint, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SourceLink: View {
    let title: String
    let address: String
    var body: some View {
        if let url = URL(string: address), url.scheme == "https", url.host != nil {
            Link(destination: url) {
                HStack { Image(systemName: "arrow.up.right.square"); Text(title); Spacer(); Image(systemName: "arrow.up.right") }
                    .font(.subheadline).foregroundStyle(AtlasTheme.mint).padding(.vertical, 8)
            }
        }
    }
}
