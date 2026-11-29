import Foundation
import Testing
import TasteCore

@Suite struct VocabularyCompletenessTests {
    // Intent: the approved Taste Guide plan gives all 136 words meanings, cues, effects and examples,
    // with related words that resolve and all 15 areas available to the labeller.
    @Test func sharedVocabularyIsComplete() throws {
        let document = Fixtures.repo.appendingPathComponent("docs/craft-vocabulary.md")
        let markdown = try String(contentsOf: document, encoding: .utf8)
        let areas = markdown.components(separatedBy: "\n## ").dropFirst()
        #expect(areas.count == 15)
        var areaNames = Set<String>()
        var wordNames = Set<String>()
        var exampleIDs = Set<String>()
        var areaByWord = [String: String]()
        var relations = [(word: String, related: String)]()

        for section in areas {
            let lines = section.split(separator: "\n")
            let area = String(try #require(lines.first))
            #expect(areaNames.insert(area).inserted, "Duplicate area: \(area)")
            let lens = try #require(lines.dropFirst().first)
            #expect(lens.wholeMatch(of: #/\*\*Lens: (Form|Time|Agency|All three)\.\*\* \S.+/#) != nil, "Missing lens or description: \(area)")
            let rows = lines.dropFirst(2).filter { $0.hasPrefix("|") }.dropFirst(2)
            #expect(!rows.isEmpty, "No entries in \(area)")
            for row in rows {
                let cells = row.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                try #require(cells.count == 8, "Incomplete entry: \(row)")
                let word = cells[0]
                #expect(wordNames.insert(word.lowercased()).inserted, "Duplicate word: \(word)")
                areaByWord[word] = area
                for (field, value) in zip(["word", "meaning", "cue", "source", "effect"], cells.prefix(5)) {
                    #expect(!value.isEmpty, "Missing \(field) for \(word)")
                }
                let related = cells[6].components(separatedBy: ", ")
                relations += related.map { (word, $0) }
                let example = cells[7]
                #expect(example.wholeMatch(of: #/[a-z0-9]+(-[a-z0-9]+)*/#) != nil, "Missing or invalid example ID for \(word)")
                #expect(exampleIDs.insert(example).inserted, "Duplicate example ID: \(example)")
            }
        }

        for (word, related) in relations {
            #expect(related != word && areaByWord[related] != nil, "Invalid related word for \(word): \(related)")
        }
        #expect(wordNames.count == 136)
        let labellingWords = Vocabulary.parse(markdown)
        #expect(labellingWords.count == wordNames.count)
        #expect(Set(labellingWords.map(\.word)) == Set(areaByWord.keys))
        for entry in labellingWords {
            #expect(areaByWord[entry.word] == entry.area, "Labeller read \(entry.word) under the wrong area")
        }
    }
}
