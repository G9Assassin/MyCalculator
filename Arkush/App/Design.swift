import SwiftUI
import PDFKit

enum ScanTheme {
    static let background = Color(red: 0.955, green: 0.957, blue: 0.945)
    static let ink = Color(red: 0.12, green: 0.16, blue: 0.2)
    static let blue = Color(red: 0.21, green: 0.33, blue: 0.87)
    static let muted = Color(red: 0.46, green: 0.49, blue: 0.53)
    static let peach = Color(red: 0.98, green: 0.89, blue: 0.8)
    static let line = Color(red: 0.87, green: 0.88, blue: 0.87)
}
extension View {
    func paperCard(_ padding: CGFloat = 20) -> some View {
        self.padding(padding).background(.white, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(ScanTheme.line.opacity(0.55)))
    }
    func scanPage() -> some View { background(ScanTheme.background).toolbarBackground(ScanTheme.background, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar) }
}
struct ScanEyebrow: View {
    let title: String
    var body: some View { Text(title.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.7).foregroundStyle(ScanTheme.muted) }
}
struct ScanButton: View {
    let title: String
    var icon = "plus"
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 17) }
            .buttonStyle(.plain).foregroundStyle(.white).background(disabled ? ScanTheme.muted : ScanTheme.blue, in: RoundedRectangle(cornerRadius: 17)).disabled(disabled)
    }
}
struct PageThumbnail: View {
    let page: DraftPage
    var showOriginal = false
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }.task(id: "\(page.id)-\(page.turns)-\(page.filter.rawValue)-\(page.adjustments.hashValue)-\(page.url.lastPathComponent)-\(showOriginal)") {
            do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
            let result = await Task.detached(priority: .userInitiated) { page.image(limit: 900, applyFilter: !showOriginal) }.value
            guard !Task.isCancelled else { return }
            image = result
        }
    }
}
struct BookletPaperPreview: View {
    let pages: [DraftPage]
    var body: some View {
        GeometryReader { geometry in
            let factor = geometry.size.width / PaperLayout.a4.width
            ZStack(alignment: .topLeading) {
                Color.white
                ForEach(Array(pages.prefix(2).enumerated()), id: \.element.id) { index, page in
                    let rect = PaperLayout.bookletFrames[index]
                    PageThumbnail(page: page).frame(width: rect.width * factor, height: rect.height * factor)
                        .position(x: rect.midX * factor, y: rect.midY * factor)
                }
            }
        }.aspectRatio(PaperLayout.a4.width / PaperLayout.a4.height, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ScanTheme.line))
    }
}
struct SavedThumbnail: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit() } else { Image(systemName: "doc.text").font(.title2).foregroundStyle(ScanTheme.blue) } }
            .task(id: url) {
                image = await Task.detached { PDFDocument(url: url)?.page(at: 0)?.thumbnail(of: CGSize(width: 250, height: 350), for: .mediaBox) }.value
            }
    }
}
struct CardPaperPreview: View {
    let pages: [DraftPage]
    var arrangement: CardArrangement = .vertical
    var scale: CardScale = .actual
    var body: some View {
        GeometryReader { geometry in
            let factor = geometry.size.width / PaperLayout.a4.width
            let frames = PaperLayout.cardFrames(arrangement: arrangement, scale: scale)
            ZStack(alignment: .topLeading) {
                Color.white
                ForEach(0..<2, id: \.self) { index in
                    let rect = frames[index]
                    Group {
                        if pages.indices.contains(index) { PageThumbnail(page: pages[index]) }
                        else { RoundedRectangle(cornerRadius: 5).fill(ScanTheme.background).overlay(Image(systemName: "creditcard").foregroundStyle(ScanTheme.line)) }
                    }.frame(width: rect.width * factor, height: rect.height * factor)
                        .position(x: rect.midX * factor, y: rect.midY * factor)
                }
            }
        }.aspectRatio(PaperLayout.a4.width / PaperLayout.a4.height, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ScanTheme.line))
    }
}
struct EmptyScans: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray").font(.system(size: 30, weight: .light)).foregroundStyle(ScanTheme.muted)
            Text("Тут будуть ваші документи").font(.subheadline.weight(.semibold))
            Text("Відскануйте перший аркуш або додайте фото.").font(.caption).foregroundStyle(ScanTheme.muted).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 28)
    }
}
