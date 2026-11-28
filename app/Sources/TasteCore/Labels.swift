import Foundation

public struct VocabularyWord: Codable, Equatable, Sendable {
    public var word: String
    public var area: String
}

public enum Vocabulary {
    /// Reads the craft words from the project's vocabulary document: the first column of each table under a `##` heading.
    public static func parse(_ markdown: String) -> [VocabularyWord] {
        var area = "", out: [VocabularyWord] = []
        for line in markdown.components(separatedBy: .newlines) {
            if line.hasPrefix("## ") { area = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces); continue }
            guard line.hasPrefix("|"), !area.isEmpty else { continue }
            let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count > 2 else { continue }
            let word = cells[1]
            if word.isEmpty || word == "Word" || word.allSatisfy({ $0 == "-" || $0 == ":" || $0 == " " }) { continue }
            out.append(VocabularyWord(word: word, area: area))
        }
        return out
    }
}

public struct LabelSettings: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var dailyLimit: Int
    public var day: String
    public var usedToday: Int

    public static let standard = LabelSettings(enabled: true, dailyLimit: 20, day: "", usedToday: 0)
}

public enum LabelOutcome: String, Codable, Sendable {
    case labelled, keptOff, limitReached, disabled, failed, nothingToSend
}

/// Adds removable craft words after a save. Saving and search never wait on it, and a reference kept off Claude is never sent.
public final class Labeler: @unchecked Sendable {
    public typealias Runner = (_ prompt: String, _ imagePath: String?) async throws -> String

    let library: Library
    let vocabulary: [VocabularyWord]
    let runner: Runner
    let lock = NSLock()
    var settingsFile: URL { library.stateDir.appendingPathComponent("labels.json") }

    public init(library: Library, vocabulary: [VocabularyWord], runner: @escaping Runner) {
        self.library = library; self.vocabulary = vocabulary; self.runner = runner
    }

    static func today(_ now: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: now)
    }

    public func settings(now: Date = Date()) -> LabelSettings {
        lock.lock(); defer { lock.unlock() }
        var s = (try? JSON.decoder.decode(LabelSettings.self, from: Data(contentsOf: settingsFile))) ?? .standard
        if s.day != Labeler.today(now) { s.day = Labeler.today(now); s.usedToday = 0 }
        return s
    }

    public func save(_ s: LabelSettings) {
        lock.lock(); defer { lock.unlock() }
        try? JSON.encoder.encode(s).write(to: settingsFile, options: .atomic)
    }

    /// Takes one request from today's allowance, or returns false when the limit is reached.
    func reserve(now: Date) -> Bool {
        var s = settings(now: now)
        guard s.usedToday < s.dailyLimit else { return false }
        s.usedToday += 1
        save(s)
        return true
    }

    public func prompt(for r: Reference) -> String {
        let words = Dictionary(grouping: vocabulary, by: { $0.area }).sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value.map { $0.word }.joined(separator: ", "))" }.joined(separator: "\n")
        var facts = ["Title: \(r.title)", "Kind: \(r.kind.label)"]
        if let u = r.url { facts.append("Link: \(u)") }
        if let d = r.description, !d.isEmpty { facts.append("Description: \(d)") }
        if let p = r.part { facts.append("Marked part: \(p.label)") }
        return """
        You label one saved design reference with craft words. Choose at most 4 words from this list that you can actually see or read evidence for; choose none if unsure.
        \(words)

        \(facts.joined(separator: "\n"))
        Reply with only a JSON array of the chosen words, exactly as written in the list, for example ["Visual metaphor"].
        """
    }

    func imagePath(for r: Reference) -> String? {
        guard let file = r.latest(.visible)?.file ?? (r.original?.contentType.hasPrefix("image/") == true && r.original?.contentType != "image/svg+xml" ? r.original?.file : nil) else { return nil }
        return try? library.fileURL(r.id, file).path
    }

    public func parse(_ output: String, removed: [String]) -> [Label] {
        guard let start = output.firstIndex(of: "["), let end = output.lastIndex(of: "]"), start < end,
              let arr = try? JSONSerialization.jsonObject(with: Data(output[start...end].utf8)) as? [Any] else { return [] }
        var out: [Label] = []
        for case let w as String in arr {
            guard let v = vocabulary.first(where: { $0.word.lowercased() == w.lowercased() }),
                  !removed.contains(where: { $0.lowercased() == v.word.lowercased() }),
                  !out.contains(where: { $0.word == v.word }) else { continue }
            out.append(Label(word: v.word, area: v.area, source: "claude"))
            if out.count == 4 { break }
        }
        return out
    }

    @discardableResult
    public func label(_ id: String, now: Date = Date()) async -> LabelOutcome {
        guard let r = library.get(id) else { return .failed }
        if r.keepOffClaude { _ = try? library.update(id) { $0.labelState = "Kept off Claude" }; return .keptOff }
        if r.kind == .name && (r.description ?? "").isEmpty { return .nothingToSend }
        guard settings(now: now).enabled else { return .disabled }
        guard reserve(now: now) else { _ = try? library.update(id) { $0.labelState = "Waiting: today's label limit is used" }; return .limitReached }
        _ = try? library.update(id) { $0.labelState = "Asking Claude for craft words" }
        do {
            let output = try await runner(prompt(for: r), imagePath(for: r))
            // Re-read: the captain may have chosen Keep off Claude or removed a word while the request ran.
            guard let now = library.get(id), !now.keepOffClaude else { return .keptOff }
            let labels = parse(output, removed: now.removedLabels)
            try library.update(id) {
                $0.labels = labels
                $0.labelState = labels.isEmpty ? "Claude suggested no craft words" : "Craft words from Claude"
            }
            return .labelled
        } catch {
            _ = try? library.update(id) { $0.labelState = "Labelling failed; saving was not affected" }
            return .failed
        }
    }
}
