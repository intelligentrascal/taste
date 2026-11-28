import Foundation
import Testing
@testable import TasteCore

/// Intent: the agreed plan's saving rules. The original is kept unchanged, a bare name is never turned into a
/// guessed source, a skill link keeps the ref it was pasted at, and a video link keeps its moment.
@Suite struct SavingTests {
    @Test func originalFileIsKeptByteForByte() throws {
        let lib = Fixtures.library()
        let ref = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        let stored = try lib.fileURL(ref.id, try #require(ref.original).file)
        #expect(try Data(contentsOf: stored) == Data(contentsOf: Fixtures.icon))
        #expect(ref.kind == .image)
    }

    @Test func nameOnlyIsNotGuessed() {
        #expect(Links.classify("Swiss poster grid from the 1960s") == .name("Swiss poster grid from the 1960s"))
    }

    @Test func skillLinkKeepsSourcePathAndRef() {
        guard case let .skill(source, path, ref, _) = Links.classify("https://github.com/Leonxlnx/taste-skill/tree/main/skills/design-taste-frontend") else {
            Issue.record("Not read as a skill"); return
        }
        #expect(source == "Leonxlnx/taste-skill")
        #expect(path == "skills/design-taste-frontend")
        #expect(ref == "main")
    }

    @Test func videoLinkKeepsItsMoment() {
        guard case let .videoLink(_, moment) = Links.classify("https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=62s") else {
            Issue.record("Not read as a video link"); return
        }
        #expect(moment == "1:02")
    }

    @Test func pathsOutsideAReferenceAreRefused() throws {
        let lib = Fixtures.library()
        let ref = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        #expect(throws: (any Error).self) { try lib.fileURL(ref.id, "../../State/labels.json") }
    }
}
