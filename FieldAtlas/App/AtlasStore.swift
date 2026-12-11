import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AtlasStore: ObservableObject {
    @Published private(set) var archive = AtlasArchive()
    @Published var error: String?
    private let fileURL: URL
    private let snapshotMode: Bool
    private var loadFailed = false
    init(snapshotMode: Bool = false) {
        self.snapshotMode = snapshotMode
        fileURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("field-atlas-v1.json")
        do {
            if !snapshotMode, FileManager.default.fileExists(atPath: fileURL.path) {
                archive = try ArchiveCodec.decode(Data(contentsOf: fileURL))
            } else {
                guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json") else {
                    throw AtlasError.invalid("Не вдалося відкрити вбудований каталог.")
                }
                archive = try ArchiveCodec.decode(Data(contentsOf: url))
                if snapshotMode, let rifle = archive.entries.first(where: { $0.kind == .rifle }) {
                    let p = EquipmentProfile(name: "Мій перший профіль", rifleID: rifle.id,
                        barrelLengthMM: rifle.barrelLengthMM, twistInches: rifle.twistInches, material: rifle.material)
                    archive.profiles = [p]; archive.activeProfileID = p.id
                }
            }
        } catch {
            loadFailed = true
            self.error = "Не вдалося прочитати дані. Файл збережено без змін. \(error.localizedDescription)"
        }
    }
    var entries: [CatalogEntry] { archive.entries }
    var profiles: [EquipmentProfile] { archive.profiles.sorted { $0.updatedAt > $1.updatedAt } }
    var activeProfile: EquipmentProfile? { archive.profiles.first { $0.id == archive.activeProfileID } }
    func entry(_ id: String?) -> CatalogEntry? { archive.entries.first { $0.id == id } }
    func entries(_ kind: EntryKind) -> [CatalogEntry] { archive.entries.filter { $0.kind == kind } }
    func isFavorite(_ id: String) -> Bool { archive.favoriteIDs.contains(id) }
    func toggleFavorite(_ id: String) {
        var next = archive
        if next.favoriteIDs.contains(id) { next.favoriteIDs.remove(id) } else { next.favoriteIDs.insert(id) }
        _ = commit(next)
    }
    @discardableResult func save(_ entry: CatalogEntry) -> Bool {
        var next = archive
        if let i = next.entries.firstIndex(where: { $0.id == entry.id }) { next.entries[i] = entry }
        else { next.entries.append(entry) }
        return commit(next)
    }
    @discardableResult func save(_ profile: EquipmentProfile) -> Bool {
        var next = archive; var profile = profile; profile.updatedAt = Date()
        if let i = next.profiles.firstIndex(where: { $0.id == profile.id }) { next.profiles[i] = profile }
        else { next.profiles.append(profile) }
        next.activeProfileID = profile.id
        return commit(next)
    }
    func activate(_ profile: EquipmentProfile) { var next = archive; next.activeProfileID = profile.id; _ = commit(next) }
    func delete(_ profile: EquipmentProfile) {
        var next = archive; next.profiles.removeAll { $0.id == profile.id }
        if next.activeProfileID == profile.id { next.activeProfileID = next.profiles.first?.id }
        _ = commit(next)
    }
    func importArchive(_ data: Data) -> Bool {
        do { let imported = try ArchiveCodec.decode(data); return commit(imported, recovering: true) }
        catch { self.error = "Імпорт не виконано: \(error.localizedDescription)"; return false }
    }
    private func commit(_ next: AtlasArchive, recovering: Bool = false) -> Bool {
        do {
            guard !loadFailed || recovering else { throw AtlasError.invalid("Спочатку імпортуйте справний архів.") }
            let data = try ArchiveCodec.encode(next)
            if !snapshotMode {
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    let backup = fileURL.deletingPathExtension().appendingPathExtension("backup.json")
                    let previous = try Data(contentsOf: fileURL)
                    try previous.write(to: backup, options: .atomic)
                }
                try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            archive = next; loadFailed = false; return true
        } catch { self.error = error.localizedDescription; return false }
    }
}

struct AtlasDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
