import Foundation

public struct GuideSource: Codable, Equatable, Sendable {
    public var label: String
    public var url: String
    public init(label: String, url: String) { self.label = label; self.url = url }
}

public struct GuideWord: Codable, Equatable, Sendable {
    public var word: String
    public var meaning: String
    public var cue: String
    public var source: GuideSource?
    public var effect: String
    public var alsoCalled: String
    public var related: [String]
    public var example: String
    public init(word: String, meaning: String, cue: String, source: GuideSource?, effect: String, alsoCalled: String, related: [String], example: String) {
        self.word = word; self.meaning = meaning; self.cue = cue; self.source = source; self.effect = effect
        self.alsoCalled = alsoCalled; self.related = related; self.example = example
    }
}

public struct GuideArea: Codable, Equatable, Sendable {
    public var name: String
    public var lens: String
    public var blurb: String
    public var words: [GuideWord]
}

/// The Guide reads the same vocabulary document as the labeller, so the words a save can carry and the words the Guide explains never drift apart.
public enum Guide {
    /// Reads each `## Area`, its `**Lens: X.** blurb` line and its eight-column table
    /// (word, meaning, cue, source, effect, also called, related words, example ID). Markdown emphasis is dropped; the source keeps its link.
    public static func parse(_ markdown: String) -> [GuideArea] {
        var areas: [GuideArea] = []
        for line in markdown.components(separatedBy: .newlines) {
            if line.hasPrefix("## ") {
                areas.append(GuideArea(name: String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces), lens: "", blurb: "", words: []))
                continue
            }
            guard !areas.isEmpty else { continue }
            if let m = line.wholeMatch(of: #/\*\*Lens: (.+?)\.\*\*\s*(.*)/#) {
                areas[areas.count - 1].lens = String(m.1); areas[areas.count - 1].blurb = plain(String(m.2)); continue
            }
            guard line.hasPrefix("|") else { continue }
            let cells = line.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count == 8, cells[0] != "Word", !cells[0].allSatisfy({ $0 == "-" || $0 == ":" || $0 == " " }) else { continue }
            var source: GuideSource?
            if let m = cells[3].firstMatch(of: #/\[(.+?)\]\((.+?)\)/#) { source = GuideSource(label: plain(String(m.1)), url: String(m.2)) }
            else if !cells[3].isEmpty { source = GuideSource(label: plain(cells[3]), url: "") }
            areas[areas.count - 1].words.append(GuideWord(
                word: cells[0], meaning: plain(cells[1]), cue: plain(cells[2]), source: source, effect: plain(cells[4]),
                alsoCalled: plain(cells[5]), related: cells[6].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                example: cells[7]))
        }
        return areas.filter { !$0.words.isEmpty }
    }

    static func plain(_ s: String) -> String { s.replacingOccurrences(of: "*", with: "") }
}
