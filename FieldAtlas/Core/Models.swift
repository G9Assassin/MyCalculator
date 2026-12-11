import Foundation

public enum EntryKind: String, Codable, CaseIterable, Identifiable {
    case rifle, bullet, cartridge
    public var id: String { rawValue }
    public var title: String {
        switch self { case .rifle: return "Карабіни"; case .bullet: return "Кулі"; case .cartridge: return "Набої" }
    }
    public var singular: String {
        switch self { case .rifle: return "Карабін"; case .bullet: return "Куля"; case .cartridge: return "Набій" }
    }
    public var symbol: String {
        switch self { case .rifle: return "viewfinder"; case .bullet: return "capsule.portrait"; case .cartridge: return "shippingbox" }
    }
}

public struct CatalogEntry: Codable, Identifiable, Equatable, Hashable {
    public var id: String
    public var kind: EntryKind
    public var manufacturer: String
    public var name: String
    public var designation: String
    public var barrelLengthMM: Double?
    public var twistInches: Double?
    public var material: String
    public var coating: String
    public var massGrains: Double?
    public var diameterInches: Double?
    public var construction: String
    public var sourceTitle: String
    public var sourceURL: String
    public var sourceDate: String
    public var note: String
    public var isCustom: Bool

    public init(id: String = UUID().uuidString, kind: EntryKind = .rifle, manufacturer: String = "",
                name: String = "", designation: String = "", barrelLengthMM: Double? = nil,
                twistInches: Double? = nil, material: String = "Не вказано", coating: String = "Не вказано",
                massGrains: Double? = nil, diameterInches: Double? = nil, construction: String = "",
                sourceTitle: String = "Власний запис", sourceURL: String = "", sourceDate: String = "",
                note: String = "", isCustom: Bool = true) {
        self.id = id; self.kind = kind; self.manufacturer = manufacturer; self.name = name
        self.designation = designation; self.barrelLengthMM = barrelLengthMM; self.twistInches = twistInches
        self.material = material; self.coating = coating; self.massGrains = massGrains
        self.diameterInches = diameterInches; self.construction = construction; self.sourceTitle = sourceTitle
        self.sourceURL = sourceURL; self.sourceDate = sourceDate; self.note = note; self.isCustom = isCustom
    }
    public var searchText: String { "\(manufacturer) \(name) \(designation) \(construction)" }
}

public struct EquipmentProfile: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var rifleID: String?
    public var bulletID: String?
    public var cartridgeID: String?
    public var barrelLengthMM: Double?
    public var twistInches: Double?
    public var material: String
    public var coating: String
    public var notes: String
    public var updatedAt: Date
    public init(id: String = UUID().uuidString, name: String = "", rifleID: String? = nil,
                bulletID: String? = nil, cartridgeID: String? = nil, barrelLengthMM: Double? = nil,
                twistInches: Double? = nil, material: String = "Не вказано", coating: String = "Не вказано",
                notes: String = "", updatedAt: Date = Date()) {
        self.id = id; self.name = name; self.rifleID = rifleID; self.bulletID = bulletID
        self.cartridgeID = cartridgeID; self.barrelLengthMM = barrelLengthMM; self.twistInches = twistInches
        self.material = material; self.coating = coating; self.notes = notes; self.updatedAt = updatedAt
    }
    public var filledCount: Int {
        [rifleID != nil, bulletID != nil, cartridgeID != nil, barrelLengthMM != nil,
         twistInches != nil, material != "Не вказано", coating != "Не вказано"].filter { $0 }.count
    }
}

public struct AtlasArchive: Codable, Equatable {
    public var schemaVersion = 1
    public var entries: [CatalogEntry]
    public var profiles: [EquipmentProfile]
    public var favoriteIDs: Set<String>
    public var activeProfileID: String?
    public init(entries: [CatalogEntry] = [], profiles: [EquipmentProfile] = [],
                favoriteIDs: Set<String> = [], activeProfileID: String? = nil) {
        self.entries = entries; self.profiles = profiles; self.favoriteIDs = favoriteIDs
        self.activeProfileID = activeProfileID
    }
}

public enum AtlasError: LocalizedError {
    case invalid(String)
    public var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}

public enum ArchiveCodec {
    public static let maximumBytes = 2_000_000
    public static func decode(_ data: Data) throws -> AtlasArchive {
        guard data.count <= maximumBytes else { throw AtlasError.invalid("Файл перевищує 2 МБ.") }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(AtlasArchive.self, from: data)
        try validate(archive)
        return archive
    }
    public static func encode(_ archive: AtlasArchive) throws -> Data {
        try validate(archive)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(archive)
        guard data.count <= maximumBytes else { throw AtlasError.invalid("Архів перевищує 2 МБ.") }
        return data
    }
    public static func validate(_ archive: AtlasArchive) throws {
        guard archive.schemaVersion == 1 else { throw AtlasError.invalid("Ця версія архіву не підтримується.") }
        guard archive.entries.count <= 1000, archive.profiles.count <= 500 else {
            throw AtlasError.invalid("Забагато записів в архіві.")
        }
        let ids = Set(archive.entries.map(\.id)), profileIDs = Set(archive.profiles.map(\.id))
        guard ids.count == archive.entries.count, profileIDs.count == archive.profiles.count else {
            throw AtlasError.invalid("Архів містить повторювані ідентифікатори.")
        }
        for e in archive.entries {
            try text(e.id, limit: 100); try text(e.name, limit: 160)
            guard !e.id.isEmpty, !e.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AtlasError.invalid("Запис має містити назву.")
            }
            for value in [e.manufacturer, e.designation, e.material, e.coating, e.construction, e.sourceTitle, e.sourceDate] {
                try text(value, limit: 300)
            }
            try text(e.note, limit: 4000); try text(e.sourceURL, limit: 2000)
            if !e.sourceURL.isEmpty {
                guard let url = URL(string: e.sourceURL), url.scheme == "https", url.host != nil,
                      url.user == nil, url.password == nil else { throw AtlasError.invalid("Джерело має бути HTTPS-посиланням.") }
            }
            for number in [e.barrelLengthMM, e.twistInches, e.massGrains, e.diameterInches] { try positive(number) }
        }
        let byID = Dictionary(uniqueKeysWithValues: archive.entries.map { ($0.id, $0) })
        for p in archive.profiles {
            try text(p.id, limit: 100); try text(p.name, limit: 160); try text(p.notes, limit: 4000)
            try text(p.material, limit: 300); try text(p.coating, limit: 300)
            guard !p.id.isEmpty, !p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  p.updatedAt.timeIntervalSince1970.isFinite else { throw AtlasError.invalid("Некоректний профіль.") }
            for (id, kind) in [(p.rifleID, EntryKind.rifle), (p.bulletID, .bullet), (p.cartridgeID, .cartridge)] {
                if let id, byID[id]?.kind != kind { throw AtlasError.invalid("У профілі є некоректне посилання на каталог.") }
            }
            try positive(p.barrelLengthMM); try positive(p.twistInches)
        }
        guard archive.favoriteIDs.isSubset(of: ids), archive.activeProfileID.map({ profileIDs.contains($0) }) ?? true else {
            throw AtlasError.invalid("Архів містить відсутні посилання.")
        }
    }
    private static func text(_ value: String, limit: Int) throws {
        guard value.count <= limit else { throw AtlasError.invalid("Завелике текстове поле.") }
    }
    private static func positive(_ number: Double?) throws {
        if let number, !number.isFinite || number <= 0 || number > 1_000_000 {
            throw AtlasError.invalid("Розміри та маса мають бути додатними скінченними числами.")
        }
    }
}
