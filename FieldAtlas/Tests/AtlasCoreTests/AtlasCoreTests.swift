import XCTest
@testable import AtlasCore

final class AtlasCoreTests: XCTestCase {
    func testExactUnitsAndReverseConversions() throws {
        XCTAssertEqual(try XCTUnwrap(AtlasUnit.convert(1, from: .grain, to: .gram)), 0.06479891, accuracy: 1e-12)
        XCTAssertEqual(try XCTUnwrap(AtlasUnit.convert(25.4, from: .millimeter, to: .inch)), 1, accuracy: 1e-12)
        for value in [0.0, 0.25, 40, 123456] {
            let converted = try XCTUnwrap(AtlasUnit.convert(value, from: .grain, to: .gram))
            XCTAssertEqual(try XCTUnwrap(AtlasUnit.convert(converted, from: .gram, to: .grain)), value, accuracy: 1e-8)
        }
    }
    func testTemperaturesAndInvalidInputs() throws {
        XCTAssertEqual(try XCTUnwrap(AtlasUnit.convert(-40, from: .celsius, to: .fahrenheit)), -40, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(AtlasUnit.convert(32, from: .fahrenheit, to: .celsius)), 0, accuracy: 1e-9)
        XCTAssertNil(AtlasUnit.convert(-274, from: .celsius, to: .fahrenheit))
        XCTAssertNil(AtlasUnit.convert(-1, from: .grain, to: .gram))
        XCTAssertNil(AtlasUnit.convert(.infinity, from: .inch, to: .millimeter))
        XCTAssertNil(AtlasUnit.convert(1, from: .inch, to: .gram))
        XCTAssertNil(AtlasUnit.convert(.greatestFiniteMagnitude, from: .inch, to: .millimeter))
    }
    func testUkrainianInputAndMalformedNumbers() {
        XCTAssertEqual(AtlasNumber.parse(" 12,5 "), 12.5)
        for input in ["NaN", "inf", "", "1,2,3", "1.2.3"] { XCTAssertNil(AtlasNumber.parse(input)) }
    }
    func testArchiveRoundTripWithUnicodeAndReferences() throws {
        let entry = CatalogEntry(id: "test-rifle", name: "Мій запис", barrelLengthMM: 525)
        let profile = EquipmentProfile(id: "test-profile", name: "Профіль", rifleID: entry.id,
                                       notes: "Українська: ї є ґ", updatedAt: Date(timeIntervalSince1970: 1000))
        let archive = AtlasArchive(entries: [entry], profiles: [profile], favoriteIDs: [entry.id], activeProfileID: profile.id)
        XCTAssertEqual(try ArchiveCodec.decode(ArchiveCodec.encode(archive)), archive)
    }
    func testRejectsUnsupportedSchemaAndOversizedFiles() throws {
        var archive = AtlasArchive(); archive.schemaVersion = 99
        XCTAssertThrowsError(try ArchiveCodec.encode(archive))
        XCTAssertThrowsError(try ArchiveCodec.decode(Data(repeating: 32, count: ArchiveCodec.maximumBytes + 1)))
        XCTAssertThrowsError(try ArchiveCodec.decode(Data("broken".utf8)))
    }
    func testRejectsDuplicateIDsAndDanglingOrWrongReferences() {
        let rifle = CatalogEntry(id: "same", name: "Example")
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(entries: [rifle, rifle])))
        let bad = EquipmentProfile(name: "Example", bulletID: rifle.id)
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(entries: [rifle], profiles: [bad])))
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(favoriteIDs: ["missing"])))
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(activeProfileID: "missing")))
    }
    func testRejectsInvalidDimensionsAndUnsafeURLs() {
        var entry = CatalogEntry(name: "Example", barrelLengthMM: -1)
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(entries: [entry])))
        entry.barrelLengthMM = nil; entry.sourceURL = "javascript:alert(1)"
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(entries: [entry])))
        entry.sourceURL = "https://user:password@example.com"
        XCTAssertThrowsError(try ArchiveCodec.validate(AtlasArchive(entries: [entry])))
    }
    func testBundledCatalog() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let archive = try ArchiveCodec.decode(Data(contentsOf: root.appendingPathComponent("Resources/catalog.json")))
        XCTAssertEqual(archive.entries.filter { $0.kind == .rifle }.count, 3)
        XCTAssertEqual(archive.entries.filter { $0.kind == .bullet }.count, 3)
        XCTAssertEqual(archive.entries.filter { $0.kind == .cartridge }.count, 3)
        XCTAssertTrue(archive.entries.allSatisfy { !$0.sourceURL.isEmpty && !$0.sourceDate.isEmpty && !$0.isCustom })
    }
}
