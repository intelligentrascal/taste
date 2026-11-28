import Foundation
@testable import TasteCore

/// Real files used as test inputs: the add-on icon (a real PNG), the craft vocabulary document, and in
/// app/Tests/Fixtures a one-second H.264 clip, a six-frame GIF and an SVG that animates, all made for these tests.
enum Fixtures {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL
    static var icon: URL { repo.appendingPathComponent("extension/icon-128.png") }
    static func file(_ name: String) -> URL { repo.appendingPathComponent("app/Tests/Fixtures/\(name)") }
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
