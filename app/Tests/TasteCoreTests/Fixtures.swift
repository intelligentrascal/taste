import Foundation
@testable import TasteCore

/// Real project files used as test inputs: the add-on icon (a real PNG) and the craft vocabulary document.
enum Fixtures {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL
    static var icon: URL { repo.appendingPathComponent("extension/icon-128.png") }
    static var vocabulary: [VocabularyWord] {
        Vocabulary.parse((try? String(contentsOf: repo.appendingPathComponent("docs/craft-vocabulary.md"), encoding: .utf8)) ?? "")
    }

    static func library() -> Library {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("taste-tests-\(UUID().uuidString)", isDirectory: true)
        return Library(root: dir)
    }

    static func website(_ library: Library, title: String, url: String) throws -> Reference {
        let ref = Reference(id: Library.newId(), kind: .website, title: title, url: url, savedAt: Date(), savedFrom: "pasted link")
        return try library.create(ref)
    }
}
