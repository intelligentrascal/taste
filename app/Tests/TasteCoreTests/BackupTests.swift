import Foundation
import Testing
@testable import TasteCore

/// Intent: the agreed plan's export and restore. A restored library holds the same originals, and a damaged
/// export restores nothing.
@Suite struct BackupTests {
    @Test func exportRestoresTheSameOriginal() throws {
        let lib = Fixtures.library()
        let ref = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("taste-export-\(UUID().uuidString)")
        let report = try Backup.export(lib, to: out)

        let fresh = Fixtures.library()
        let restored = try Backup.restore(from: URL(fileURLWithPath: report.folder), into: fresh)
        #expect(restored.references == 1)
        let copy = try #require(fresh.get(ref.id))
        #expect(try Data(contentsOf: fresh.fileURL(copy.id, try #require(copy.original).file)) == Data(contentsOf: Fixtures.icon))
    }

    @Test func damagedExportRestoresNothing() throws {
        let lib = Fixtures.library()
        let ref = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("taste-export-\(UUID().uuidString)")
        let report = try Backup.export(lib, to: out)
        let original = URL(fileURLWithPath: report.folder).appendingPathComponent("references/\(ref.id)/\(try #require(ref.original).file)")
        try Data("damaged".utf8).write(to: original)

        let fresh = Fixtures.library()
        let restored = try Backup.restore(from: URL(fileURLWithPath: report.folder), into: fresh)
        #expect(restored.references == 0)
        #expect(!restored.mismatched.isEmpty)
        #expect(fresh.all().isEmpty)
    }
}
