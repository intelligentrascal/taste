import Foundation

public struct SearchHit: Codable, Equatable, Sendable {
    public var id: String
    public var score: Double
    public var matched: Int
    public var of: Int
    /// Plain words saying where each remembered word was found, so the person can judge the result themselves.
    public var reasons: [String]
}

public struct SearchResult: Codable, Equatable, Sendable {
    public var hits: [SearchHit]
    /// True when the best results are equally good; the interface then says so instead of picking one.
    public var tie: Bool
}

/// Offline search over the words Taste keeps. It works without Claude and never sends anything anywhere.
public enum Search {
    static let filler: Set<String> = ["the", "a", "an", "of", "with", "and", "i", "my", "that", "as", "in", "on", "for", "to", "where", "me", "it", "its", "is", "was", "this", "one", "from", "by", "at", "or", "remember", "saved", "save", "some", "thing", "like"]

    public static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !filler.contains($0) }
    }

    static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.count > suffix.count + 2 && word.hasSuffix(suffix) {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    struct Field { let name: String; let weight: Double; let text: String }

    static func fields(_ r: Reference) -> [Field] {
        var f: [Field] = [
            Field(name: "the title", weight: 5, text: r.title),
            Field(name: "the description", weight: 3, text: r.description ?? ""),
            Field(name: "your note", weight: 3, text: r.note),
            Field(name: "the kind", weight: 2, text: r.kind.label),
            Field(name: "the craft labels", weight: 2, text: r.labels.map { $0.word }.joined(separator: " ")),
        ]
        if let url = r.url, let u = URL(string: url) { f.append(Field(name: "the source", weight: 2, text: (u.host ?? "") + " " + u.path)) }
        if let c = r.crewFind { f.append(Field(name: "the crew find credit", weight: 1, text: "crew find " + c.from)) }
        if let repo = r.repository { f.append(Field(name: "the repository", weight: 2, text: [repo.owner, repo.name, repo.description ?? ""].joined(separator: " "))) }
        if let s = r.skill { f.append(Field(name: "the skill source", weight: 2, text: s.source + " " + s.path)) }
        if let font = r.font { f.append(Field(name: "the font", weight: 3, text: font.family + " " + (font.style ?? ""))) }
        if let p = r.part { f.append(Field(name: "the marked part", weight: 3, text: p.label)) }
        if let a = r.asset { f.append(Field(name: "the asset type", weight: 1, text: a.assetKind + " " + a.format)) }
        if let o = r.original { f.append(Field(name: "the file name", weight: 2, text: o.name)) }
        return f
    }

    public static func run(_ query: String, in refs: [Reference], filter: LibraryFilter = LibraryFilter(), pastedText: (Reference) -> String? = { _ in nil }) -> SearchResult {
        let pool = filter.apply(refs)
        let words = Array(NSOrderedSet(array: tokens(query))) as? [String] ?? []
        guard !words.isEmpty else {
            return SearchResult(hits: pool.map { SearchHit(id: $0.id, score: 0, matched: 0, of: 0, reasons: []) }, tie: false)
        }
        var hits: [SearchHit] = []
        for r in pool {
            var source = fields(r)
            if let text = pastedText(r) { source.append(Field(name: "the pasted text", weight: 3, text: text)) }
            let fs = source.map { ($0, Set(tokens($0.text).map(stem))) }
            var score = 0.0, matched = 0, reasons: [String: [String]] = [:], order: [String] = []
            for word in words {
                let w = stem(word)
                var best: (Field, Double)?
                for (field, set) in fs {
                    let exact = set.contains(w)
                    let prefix = !exact && w.count >= 3 && set.contains { $0.hasPrefix(w) }
                    guard exact || prefix else { continue }
                    let s = field.weight * (exact ? 1 : 0.6)
                    if best == nil || s > best!.1 { best = (field, s) }
                }
                if let (field, s) = best {
                    score += s; matched += 1
                    if reasons[field.name] == nil { order.append(field.name) }
                    reasons[field.name, default: []].append(word)
                }
            }
            guard matched > 0 else { continue }
            let coverage = Double(matched) / Double(words.count)
            let lines = order.map { name in "“\(reasons[name]!.joined(separator: "”, “"))” in \(name)" }
            hits.append(SearchHit(id: r.id, score: score * coverage * coverage, matched: matched, of: words.count, reasons: lines))
        }
        hits.sort { $0.score != $1.score ? $0.score > $1.score : $0.id > $1.id }
        let tie = hits.count > 1 && abs(hits[0].score - hits[1].score) < 0.01 && hits[0].matched == hits[1].matched
        return SearchResult(hits: hits, tie: tie)
    }
}
