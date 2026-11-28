import Foundation
import Testing
@testable import TasteCore

/// Intent: the captain's v1 ask to filter the Library "with pills and combination of pills" instead of a
/// drop-down. Several pills can be on at once; two kinds show both kinds, and a craft label narrows them.
@Suite struct FilterTests {
    struct Shelf {
        let lib: Library
        let clay: Reference, dia: Reference, icon: Reference
    }

    func shelf() throws -> Shelf {
        let lib = Fixtures.library()
        let clay = try lib.update(try Fixtures.website(lib, title: "Clay", url: "https://www.clay.com/").id) {
            $0.labels = [Label(word: "Visual metaphor", area: nil, source: "claude"), Label(word: "Negative space", area: nil, source: "claude")]
        }
        let dia = try lib.update(try Fixtures.website(lib, title: "Dia", url: "https://www.diabrowser.com/").id) {
            $0.labels = [Label(word: "Negative space", area: nil, source: "claude")]
            $0.crewFind = CrewFind(from: "21st.dev")
        }
        let icon = try lib.update(try lib.importFile(Fixtures.icon, savedFrom: "dropped file").id) {
            $0.labels = [Label(word: "Visual metaphor", area: nil, source: "claude")]
        }
        _ = try Fixtures.website(lib, title: "GSAP", url: "https://gsap.com/")
        _ = try lib.create(Reference(id: Library.newId(), kind: .name, title: "Swiss poster grid from the 1960s", savedAt: Date(), savedFrom: "typed name"))
        return Shelf(lib: lib, clay: clay, dia: dia, icon: icon)
    }

    func ids(_ s: Shelf, _ f: LibraryFilter, query: String = "") -> Set<String> {
        Set(Search.run(query, in: s.lib.all(), filter: f).hits.map(\.id))
    }

    @Test func twoKindsShowBothKinds() throws {
        let s = try shelf()
        let found = ids(s, LibraryFilter(kinds: [.image, .website]))
        #expect(found.count == 4)
        #expect(ids(s, LibraryFilter(kinds: [.image])) == [s.icon.id])
    }

    @Test func aLabelNarrowsAKind() throws {
        let s = try shelf()
        #expect(ids(s, LibraryFilter(kinds: [.website], labels: ["Visual metaphor"])) == [s.clay.id])
        #expect(ids(s, LibraryFilter(labels: ["Visual metaphor", "Negative space"])) == [s.clay.id])
    }

    @Test func aDetailNarrowsAndWorksWithSearch() throws {
        let s = try shelf()
        #expect(ids(s, LibraryFilter(traits: [.crewFind])) == [s.dia.id])
        #expect(ids(s, LibraryFilter(labels: ["Negative space"]), query: "clay") == [s.clay.id])
    }

    @Test func onlyPillsSomethingCarriesAreOffered() throws {
        let s = try shelf()
        let pills = Filters.pills(for: s.lib.all())
        #expect(pills.map(\.label) == ["Image", "Name only", "Website", "Crew find", "Negative space", "Visual metaphor"])
        #expect(pills.first { $0.label == "Website" }?.count == 3)
    }
}
