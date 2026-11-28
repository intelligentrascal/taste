import Foundation
import ImageIO

/// What a Library card shows of a reference: the thing itself where Taste holds it, moving when it moves.
public enum CardPreview: Equatable, Sendable {
    /// A recording or clip, played muted and looped while on screen.
    case clip(file: String)
    /// A picture whose file holds its own motion: a GIF, PNG or WebP with more than one frame, or an SVG that animates.
    case animatedPicture(file: String)
    case picture(file: String)
    case specimen(file: String, family: String)
    /// A saved HTML file, drawn without scripts or network.
    case page(file: String)
    /// The opening lines of a code or text file.
    case excerpt(String)
    /// Nothing Taste can draw; the card names what it is.
    case none

    public var moves: Bool {
        switch self {
        case .clip, .animatedPicture, .page: return true
        default: return false
        }
    }

    public static func of(_ r: Reference, in library: Library) -> CardPreview {
        if let m = r.latest(.motion), let f = m.file { return .clip(file: f) }
        if let o = r.original {
            let type = o.contentType
            let url = try? library.fileURL(r.id, o.file)
            if type.hasPrefix("video/") { return .clip(file: o.file) }
            if type.hasPrefix("image/") {
                return url.map { isAnimated($0, contentType: type) } == true ? .animatedPicture(file: o.file) : .picture(file: o.file)
            }
            if type.hasPrefix("font/") { return .specimen(file: o.file, family: r.font?.family ?? r.title) }
            if type == "text/html" { return .page(file: o.file) }
            if type.hasPrefix("text/") || type == "application/json", let url, let text = excerpt(url) { return .excerpt(text) }
        }
        if let t = r.thumbnailFile { return .picture(file: t) }
        return .none
    }

    // Originals are kept byte for byte and never rewritten, so a reading per path stays true.
    private static let cache = NSCache<NSString, NSString>()

    static func isAnimated(_ url: URL, contentType: String) -> Bool {
        let key = "anim:\(url.path)" as NSString
        if let v = cache.object(forKey: key) { return v == "1" }
        let animated: Bool
        if contentType == "image/svg+xml" {
            let head = (try? FileHandle(forReadingFrom: url)).flatMap { h -> Data? in defer { try? h.close() }; return try? h.read(upToCount: 512 * 1024) }
            let text = head.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            animated = ["<animate", "<set ", "@keyframes", "animation:", "animation-name"].contains { text.contains($0) }
        } else if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            animated = CGImageSourceGetCount(src) > 1
        } else {
            animated = false
        }
        cache.setObject(animated ? "1" : "0", forKey: key)
        return animated
    }

    static let excerptLines = 12

    static func excerpt(_ url: URL) -> String? {
        let key = "text:\(url.path)" as NSString
        if let v = cache.object(forKey: key) { return v as String }
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let data = try? h.read(upToCount: 8 * 1024), !data.isEmpty else { return nil }
        // A cut can split a multi-byte character; decoding lossily keeps the lines before it.
        let text = String(decoding: data, as: UTF8.self)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { String($0.prefix(120)).replacingOccurrences(of: "\t", with: "  ") }
        let firstContent = lines.firstIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? 0
        let out = lines[firstContent...].prefix(excerptLines).joined(separator: "\n")
        guard !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        cache.setObject(out as NSString, forKey: key)
        return out
    }
}
