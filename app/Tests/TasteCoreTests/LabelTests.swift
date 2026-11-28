import Foundation
import Testing
@testable import TasteCore

/// Intent: the agreed plan's craft labels. Only words from the project's craft vocabulary are kept, a word the
/// captain removed never comes back, and a reference kept off Claude is never sent.
@Suite struct LabelTests {
    @Test func onlyVocabularyWordsSurvive() {
        let lib = Fixtures.library()
        let labeler = Labeler(library: lib, vocabulary: Fixtures.vocabulary) { _, _ in "" }
        let labels = labeler.parse(#"["negative space", "Bold", "Grid", "Visual metaphor"]"#, removed: ["Grid"])
        #expect(labels.map(\.word) == ["Negative space", "Visual metaphor"])
    }

    @Test func keptOffClaudeIsNeverSent() async throws {
        let lib = Fixtures.library()
        var ref = try lib.importFile(Fixtures.icon, savedFrom: "dropped file", keepOffClaude: true)
        let sent = Counter()
        let labeler = Labeler(library: lib, vocabulary: Fixtures.vocabulary) { _, _ in sent.add(); return #"["Grid"]"# }
        let outcome = await labeler.label(ref.id)
        ref = try #require(lib.get(ref.id))
        #expect(outcome == .keptOff)
        #expect(sent.value == 0)
        #expect(ref.labels.isEmpty)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.lock(); n += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}
