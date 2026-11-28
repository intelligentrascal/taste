import Foundation
import Testing
@testable import TasteCore

/// Intent: the agreed plan's selected-only share. A share holds only the references the captain chose, links only
/// unless a copy is picked, copies only with permission confirmed, and notes only when asked.
@Suite struct SharingTests {
    @Test func shareHoldsOnlyTheChosenReference() throws {
        let lib = Fixtures.library()
        let clay = try Fixtures.website(lib, title: "Clay", url: "https://www.clay.com/")
        _ = try Fixtures.website(lib, title: "Dia", url: "https://www.diabrowser.com/")
        let poster = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")

        let request = ShareRequest(items: [ShareItem(id: clay.id, scope: "whole", copy: nil, viewed: nil)], includeNotes: false, message: "", permissionConfirmed: false)
        let preview = try Sharing.preview(request, library: lib)

        #expect(preview.text.contains("Clay · https://www.clay.com/"))
        #expect(!preview.text.contains("Dia"))
        #expect(!preview.text.contains(poster.title))
        #expect(preview.copies.isEmpty)
        #expect(preview.problems.isEmpty)
    }

    @Test func copiesNeedPermissionAndMatchTheOriginal() throws {
        let lib = Fixtures.library()
        let poster = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        var request = ShareRequest(items: [ShareItem(id: poster.id, scope: "whole", copy: "original", viewed: nil)], includeNotes: false, message: "", permissionConfirmed: false)

        #expect(throws: TasteError.self) { try Sharing.prepare(request, library: lib) }

        request.permissionConfirmed = true
        let prepared = try Sharing.prepare(request, library: lib)
        let folder = URL(fileURLWithPath: prepared.folder)
        let written = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        #expect(written == ["A-icon-128-original.png", "share.txt"])
        #expect(try Data(contentsOf: folder.appendingPathComponent("A-icon-128-original.png")) == Data(contentsOf: Fixtures.icon))
    }

    @Test func notesStayOutUnlessIncluded() throws {
        let lib = Fixtures.library()
        let clay = try Fixtures.website(lib, title: "Clay", url: "https://www.clay.com/")
        try lib.update(clay.id) { $0.note = "Private thought about the hero" }
        var request = ShareRequest(items: [ShareItem(id: clay.id, scope: "whole", copy: nil, viewed: nil)], includeNotes: false, message: "", permissionConfirmed: false)

        #expect(!(try Sharing.preview(request, library: lib).text.contains("Private thought about the hero")))
        request.includeNotes = true
        #expect(try Sharing.preview(request, library: lib).text.contains("Saved note: Private thought about the hero"))
    }
}
