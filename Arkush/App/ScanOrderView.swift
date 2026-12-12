import SwiftUI
import UIKit

struct ScanOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var draft: ScanDraft
    var body: some View {
        VStack(alignment: .leading,spacing: 12) {
            Text("Затисніть мініатюру та перетягніть. Біля краю список прокручується автоматично.").font(.subheadline).foregroundStyle(ScanTheme.muted).padding(.horizontal,20)
            OrderGrid(draft: draft).accessibilityIdentifier("scan-order-grid")
            Text(draft.mode == .booklet ? "Пари 1–2, 3–4 перебудовуються автоматично. Після закриття збережіть документ." : "Новий порядок застосовано в редакторі. Після закриття збережіть документ.")
                .font(.caption).foregroundStyle(ScanTheme.muted).padding(.horizontal,20).padding(.bottom,10)
        }.padding(.top,12).scanPage().navigationTitle("Порядок сканів").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
    }
}

private final class OrderCell: UICollectionViewCell {
    static let reuseID = "ScanOrderCell"
    let thumbnail = UIImageView(), title = UILabel(), detail = UILabel()
    var representedID: UUID?
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .white; contentView.layer.cornerRadius = 17; contentView.layer.borderWidth = 0.5
        contentView.layer.borderColor = UIColor(white: 0.85,alpha: 1).cgColor
        thumbnail.contentMode = .scaleAspectFit; thumbnail.clipsToBounds = true
        title.font = .preferredFont(forTextStyle: .subheadline); title.adjustsFontForContentSizeCategory = true
        detail.font = .preferredFont(forTextStyle: .caption1); detail.textColor = .secondaryLabel; detail.numberOfLines = 2
        let stack = UIStackView(arrangedSubviews: [thumbnail,title,detail]); stack.axis = .vertical; stack.spacing = 8; stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor,constant: 12),stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor,constant: -12),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor,constant: 12),stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor,constant: -12),thumbnail.heightAnchor.constraint(greaterThanOrEqualToConstant: 110)])
        isAccessibilityElement = true; accessibilityTraits = [.button]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func prepareForReuse() { super.prepareForReuse(); representedID = nil; thumbnail.image = nil; accessibilityCustomActions = nil }
}

private struct OrderGrid: UIViewRepresentable {
    @ObservedObject var draft: ScanDraft
    func makeCoordinator() -> Coordinator { Coordinator(draft: draft) }
    func makeUIView(context: Context) -> UICollectionView {
        let layout = UICollectionViewFlowLayout(); layout.minimumInteritemSpacing = 12; layout.minimumLineSpacing = 12
        let view = UICollectionView(frame: .zero,collectionViewLayout: layout)
        view.backgroundColor = .clear; view.contentInset = UIEdgeInsets(top: 8,left: 16,bottom: 20,right: 16)
        view.register(OrderCell.self,forCellWithReuseIdentifier: OrderCell.reuseID)
        view.dataSource = context.coordinator; view.delegate = context.coordinator
        view.dragDelegate = context.coordinator; view.dropDelegate = context.coordinator; view.dragInteractionEnabled = true
        view.alwaysBounceVertical = true; view.accessibilityIdentifier = "scan-order-grid"
        return view
    }
    func updateUIView(_ view: UICollectionView, context: Context) {
        let incoming = draft.pages
        guard !context.coordinator.dropping else { return }
        if context.coordinator.pages.map(\.id) != incoming.map(\.id) || context.coordinator.pages.map(\.fingerprint) != incoming.map(\.fingerprint) {
            context.coordinator.pages = incoming; view.reloadData()
        }
    }
    static func dismantleUIView(_ view: UICollectionView,coordinator: Coordinator) { coordinator.queue.cancelAllOperations() }
    @MainActor final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDragDelegate, UICollectionViewDropDelegate {
        let draft: ScanDraft
        var pages: [DraftPage]
        var dropping = false
        let queue: OperationQueue = { let queue = OperationQueue(); queue.maxConcurrentOperationCount = 2; queue.qualityOfService = .userInitiated; return queue }()
        let cache = NSCache<NSString,UIImage>()
        init(draft: ScanDraft) { self.draft = draft; self.pages = draft.pages; cache.countLimit = 45 }
        func collectionView(_ collectionView: UICollectionView,numberOfItemsInSection section: Int) -> Int { pages.count }
        func collectionView(_ collectionView: UICollectionView,layout collectionViewLayout: UICollectionViewLayout,sizeForItemAt indexPath: IndexPath) -> CGSize {
            let columns: CGFloat = collectionView.bounds.width > 650 ? 3 : 2
            return CGSize(width: max(100,(collectionView.bounds.width - 32 - (columns - 1) * 12) / columns),height: 235)
        }
        func collectionView(_ collectionView: UICollectionView,cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: OrderCell.reuseID,for: indexPath) as! OrderCell
            let page = pages[indexPath.item], number = indexPath.item + 1
            cell.representedID = page.id; cell.title.text = draft.mode == .card ? (number == 1 ? "Лицьова сторона" : "Зворотна сторона") : "Скан №\(number)"
            cell.detail.text = draft.mode == .booklet ? "A4 №\(indexPath.item / 2 + 1) · \(number % 2 == 1 ? "зверху" : "знизу")" : "Затисніть і перетягніть"
            cell.accessibilityIdentifier = "order-page-" + page.id.uuidString
            cell.accessibilityLabel = cell.title.text
            cell.accessibilityValue = "Позиція \(number) із \(pages.count)"
            cell.accessibilityHint = "Доступні дії переміщення вище або нижче."
            cell.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: "Вище") { [weak self,weak collectionView] _ in self?.accessibleMove(page.id,offset: -1,view: collectionView) ?? false },
                UIAccessibilityCustomAction(name: "Нижче") { [weak self,weak collectionView] _ in self?.accessibleMove(page.id,offset: 1,view: collectionView) ?? false }
            ]
            let key = (page.id.uuidString + page.fingerprint) as NSString
            if let image = cache.object(forKey: key) { cell.thumbnail.image = image }
            else {
                cell.thumbnail.image = nil
                queue.addOperation { [weak self,weak cell] in
                    let image = autoreleasepool { page.image(limit: 380) }
                    DispatchQueue.main.async {
                        guard let image else { return }; self?.cache.setObject(image,forKey: key)
                        if cell?.representedID == page.id { cell?.thumbnail.image = image }
                    }
                }
            }
            return cell
        }
        private func accessibleMove(_ id: UUID, offset: Int, view: UICollectionView?) -> Bool {
            guard let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + offset), draft.move(pageID: id,to: index + offset) else { return false }
            pages = draft.pages; view?.reloadData(); UISelectionFeedbackGenerator().selectionChanged(); return true
        }
        func collectionView(_ collectionView: UICollectionView,itemsForBeginning session: UIDragSession,at indexPath: IndexPath) -> [UIDragItem] {
            guard pages.indices.contains(indexPath.item) else { return [] }
            let id = pages[indexPath.item].id
            let item = UIDragItem(itemProvider: NSItemProvider(object: id.uuidString as NSString)); item.localObject = id
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return [item]
        }
        func collectionView(_ collectionView: UICollectionView,dragSessionIsRestrictedToDraggingApplication session: UIDragSession) -> Bool { true }
        func collectionView(_ collectionView: UICollectionView,dropSessionDidUpdate session: UIDropSession,withDestinationIndexPath destinationIndexPath: IndexPath?) -> UICollectionViewDropProposal {
            UICollectionViewDropProposal(operation: session.localDragSession == nil ? .forbidden : .move,intent: session.localDragSession == nil ? .unspecified : .insertAtDestinationIndexPath)
        }
        func collectionView(_ collectionView: UICollectionView,performDropWith coordinator: UICollectionViewDropCoordinator) {
            guard let item = coordinator.items.first, let id = item.dragItem.localObject as? UUID,
                  let source = pages.firstIndex(where: { $0.id == id }), !pages.isEmpty else { return }
            // A drop inside the top/bottom content inset may not have an index path.
            // Use the nearest visible end, so holding at the edge can also drop at the beginning.
            let point = coordinator.session.location(in: collectionView)
            let visible = collectionView.indexPathsForVisibleItems.map(\.item).sorted()
            let fallback = point.y < collectionView.bounds.midY ? (visible.first ?? 0) : (visible.last.map { $0 + 1 } ?? pages.count - 1)
            let target = min(max(0,coordinator.destinationIndexPath?.item ?? fallback),pages.count - 1)
            guard source != target else { return }
            dropping = true; _ = draft.move(pageID: id,to: target); pages = draft.pages
            let sourcePath = IndexPath(item: source,section: 0), targetPath = IndexPath(item: target,section: 0)
            collectionView.performBatchUpdates({ collectionView.deleteItems(at: [sourcePath]); collectionView.insertItems(at: [targetPath]) }) { [weak self,weak collectionView] _ in
                self?.dropping = false; collectionView?.reloadData()
            }
            coordinator.drop(item.dragItem,toItemAt: targetPath)
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}
