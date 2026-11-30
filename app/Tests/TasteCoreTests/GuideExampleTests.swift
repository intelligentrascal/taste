import Foundation
import Testing

@Suite struct GuideExampleTests {
    // Intent: part 3 of the approved Guide plan - one drawn example per craft word, of which 93 switch
    // between versions, 40 have a slider, 31 have Play, the eight Sound words plus Game feel, Reward schedule,
    // Pacing and Delight play a sound, Affordance and Direct manipulation can be dragged, and the bundled
    // Great Wave is used by Visual weight, Framing, Crop, Color grade and Aspect ratio.
    @Test func everyWordHasTheExampleThePlanDescribes() throws {
        let markdown = try String(contentsOf: Fixtures.repo.appendingPathComponent("docs/craft-vocabulary.md"), encoding: .utf8)
        var exampleIDs = [String: String]()
        for line in markdown.split(separator: "\n") where line.hasPrefix("|") {
            let cells = line.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count == 8, cells[0] != "Word", !cells[0].hasPrefix("---") else { continue }
            exampleIDs[cells[7]] = cells[0]
        }
        let guide = Fixtures.repo.appendingPathComponent("app/Resources/ui/guide")
        let data = try Data(contentsOf: guide.appendingPathComponent("examples.json"))
        let examples = try #require(try JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        #expect(Set(examples.keys) == Set(exampleIDs.keys))
        #expect(examples.count == 136)

        func with(_ key: String) -> Set<String> { Set(examples.filter { $0.value[key] != nil }.map { exampleIDs[$0.key] ?? $0.key }) }
        #expect(with("o").count == 93)
        #expect(with("v").count == 40)
        #expect(with("p").count == 31)
        #expect(with("snd") == ["Diegetic sound", "Sound bridge", "Attack and decay", "Earcon", "Pitch", "Timbre", "Silence", "Ambience",
                                "Game feel", "Reward schedule", "Pacing", "Delight"])
        // A sound plays on a press only, so every sounding example needs Play, and a sound for each version it has.
        for (id, e) in examples {
            guard let sounds = e["snd"] as? [[[Double]]] else { continue }
            #expect(e["p"] != nil, "\(id) sounds but has no Play")
            let versions = (e["o"] as? [String])?.count ?? 1
            // One list serves every version; otherwise each version has its own.
            #expect(sounds.count == 1 || sounds.count == versions, "\(id) has a sound list that does not match its versions")
            for note in sounds.joined() { #expect(note.count == 6, "\(id) has a note without type, frequency, start, attack, decay and gain") }
        }
        let drag = Set(examples.filter { ($0.value["h"] as? String)?.contains(#/class="[^"]*\bdg\b/#) == true }.map { exampleIDs[$0.key] ?? $0.key })
        #expect(drag == ["Affordance", "Direct manipulation"])
        #expect(FileManager.default.fileExists(atPath: guide.appendingPathComponent("great-wave.jpg").path))
        let wave = Set(examples.filter { ($0.value["h"] as? String)?.contains(#/class="[^"]*\bwv\b/#) == true }.map { exampleIDs[$0.key] ?? $0.key })
        #expect(wave == ["Visual weight", "Framing", "Crop", "Color grade", "Aspect ratio"])
    }
}
