import Foundation
import Testing
import TasteCore

@Suite struct GuideTests {
    // Intent: the approved Guide plan shows each word's meaning, cue, effect, source link, other names,
    // related words and its area's lens, read from the same vocabulary document the labeller reads.
    static let areas: [GuideArea] = {
        let url = Fixtures.repo.appendingPathComponent("docs/craft-vocabulary.md")
        return Guide.parse((try? String(contentsOf: url, encoding: .utf8)) ?? "")
    }()

    @Test func wordPageReadsEveryColumn() throws {
        let type = try #require(Self.areas.first)
        #expect(type.name == "Type")
        #expect(type.lens == "Form")
        #expect(type.blurb == "How letters, words and lines are set.")
        let kerning = try #require(type.words.first)
        #expect(kerning == GuideWord(
            word: "Kerning", meaning: "Spacing adjusted for a specific letter pair.",
            cue: "The gap in “AV” feels wider than its neighbors despite equal mechanical spacing.",
            source: GuideSource(label: "MDN: Font kerning", url: "https://developer.mozilla.org/en-US/docs/Web/CSS/font-kerning"),
            effect: "A headline reads as words instead of isolated letters.",
            alsoCalled: "Pair spacing", related: ["Tracking", "Optical center"], example: "kerning"))
    }

    @Test func emphasisIsDroppedFromShownText() throws {
        let layout = try #require(Self.areas.first { $0.name == "Layout and hierarchy" })
        let negative = try #require(layout.words.first { $0.word == "Negative space" })
        #expect(negative.cue == "Open sky separates the crest from the mountain in The Great Wave.")
    }

    @Test func lensesCoverTheFourWaysToBrowse() {
        #expect(Set(Self.areas.map(\.lens)) == ["Form", "Time", "Agency", "All three"])
        #expect(Self.areas.first { $0.name == "The whole feel" }?.lens == "All three")
    }

    @Test func aWordWithoutOtherNamesShowsNone() throws {
        let xHeight = try #require(Self.areas.flatMap(\.words).first { $0.word == "X-height" })
        #expect(xHeight.alsoCalled == "")
        #expect(xHeight.related == ["Typeface"])
    }
}
