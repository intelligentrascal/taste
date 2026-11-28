import Foundation
import Testing
@testable import TasteCore

/// Intent: the captain's v1 ask that a Library card shows what it holds, so "if it's got motion, I want to be able
/// to see that as part of it", and fonts, graphics and images show themselves. Where nothing was recorded, the card
/// must not pretend to move.
@Suite struct CardPreviewTests {
    @Test func aSavedClipPlaysInItsCard() throws {
        let lib = Fixtures.library()
        let r = try lib.importFile(Fixtures.file("clip.mp4"), savedFrom: "dropped file")
        let p = CardPreview.of(r, in: lib)
        #expect(p == .clip(file: r.original!.file))
        #expect(p.moves)
    }

    @Test func aMovingPictureIsToldFromAStillOne() throws {
        let lib = Fixtures.library()
        let gif = try lib.importFile(Fixtures.file("moving.gif"), savedFrom: "dropped file")
        let svg = try lib.importFile(Fixtures.file("orbit.svg"), savedFrom: "dropped file")
        let png = try lib.importFile(Fixtures.icon, savedFrom: "dropped file")
        #expect(CardPreview.of(gif, in: lib) == .animatedPicture(file: gif.original!.file))
        #expect(CardPreview.of(svg, in: lib) == .animatedPicture(file: svg.original!.file))
        #expect(CardPreview.of(png, in: lib) == .picture(file: png.original!.file))
    }

    @Test func aSiteWithNoRecordingShowsItsStillAndDoesNotMove() throws {
        let lib = Fixtures.library()
        let site = try Fixtures.website(lib, title: "Clay", url: "https://www.clay.com/")
        let shot = try lib.addCapture(to: site.id, kind: .visible, data: try Data(contentsOf: Fixtures.icon), ext: "png", via: "taste",
                                      session: "s1", width: 128, height: 128, state: .complete, detail: nil)
        let p = CardPreview.of(lib.get(site.id)!, in: lib)
        #expect(p == .picture(file: shot.file!))
        #expect(!p.moves)
    }

    @Test func codeShowsItsOpeningLines() throws {
        let lib = Fixtures.library()
        let source = Fixtures.repo.appendingPathComponent("extension/probe.js")
        let r = try lib.importFile(source, savedFrom: "dropped file")
        guard case .excerpt(let text) = CardPreview.of(r, in: lib) else { Issue.record("no excerpt"); return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.first == "// Page functions shared by the browser add-on and Taste's own capture. Each runs inside the saved page and")
        #expect(lines.count == CardPreview.excerptLines)
    }
}
