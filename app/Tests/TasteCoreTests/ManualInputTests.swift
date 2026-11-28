import Foundation
import Testing
@testable import TasteCore

@Suite struct ManualInputTests {
    // The approved first-open flow treats a paste as links only when every nonblank line is a link.
    @Test func linkBatchKeepsOrderAndQuery() {
        let dia = "https://www.diabrowser.com/"
        let clay = "https://www.clay.com/"
        let flower = "https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=62s"
        #expect(ManualInput.pastedText("  \(dia)\r\n\r\n\t\(clay)\n\(flower)\n") == [.link(dia), .link(clay), .link(flower)])
    }

    // The approved paste flow keeps all other content verbatim in an inert UTF-8 original.
    @Test func mixedClipboardTextIsStoredWithExactWhitespace() throws {
        let raw = "  https://www.clay.com/\r\n\r\n\tbutton:focus-visible {\r\n\t  outline: 2px solid currentColor;\r\n\t}\r\n"
        guard case .text(let text)? = ManualInput.pastedText(raw).first else {
            Issue.record("A paste with an explanatory code snippet must remain text.")
            return
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lib = Library(root: root)
        let ref = try lib.importPastedText(text)
        let reopened = try #require(Library(root: root).get(ref.id))
        let original = try #require(reopened.original)
        #expect(reopened.kind == .text)
        #expect(reopened.url == nil)
        #expect(original.contentType == "text/plain")
        #expect(try Data(contentsOf: lib.fileURL(ref.id, original.file)) == Data(raw.utf8))
    }

    // The approved preview finds a reference by words in its pasted original, not just its title.
    @Test func searchFindsWordsInPastedText() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lib = Library(root: root)
        let ref = try lib.importPastedText("button:focus-visible {\n  outline: 2px solid currentColor;\n}")
        let result = Search.run("currentColor", in: lib.all(), pastedText: lib.pastedText)
        #expect(result.hits.map(\.id) == [ref.id])
        #expect(result.hits.first?.reasons == ["“currentcolor” in the pasted text"])
    }
}
