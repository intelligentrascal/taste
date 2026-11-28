import Foundation

public enum ManualInput: Equatable {
    case link(String)
    case text(String)
    case name(String)
    case file(URL, from: String)
    case picture(Data, name: String)

    public static func pastedText(_ raw: String) -> [Self] {
        let lines = raw.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return [] }
        if lines.allSatisfy({ $0.rangeOfCharacter(from: .whitespacesAndNewlines) == nil && Links.parseURL($0) != nil }) {
            return lines.map(Self.link)
        }
        return [.text(raw)]
    }

    public var displayName: String {
        switch self {
        case .link(let source), .name(let source): return source
        case .text: return "Pasted text"
        case .file(let url, _): return url.lastPathComponent
        case .picture(_, let name): return name
        }
    }
}
