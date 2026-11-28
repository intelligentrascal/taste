import Foundation

/// What a pasted line of text turned out to be. Taste never guesses a work from a bare name.
public enum PastedThing: Equatable, Sendable {
    case website(URL)
    case repository(owner: String, name: String, url: URL)
    case skill(source: String, path: String, ref: String, url: URL)
    case videoLink(URL, moment: String?)
    case name(String)
}

public enum Links {
    public static func classify(_ raw: String) -> PastedThing {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = parseURL(text) else { return .name(text) }
        let host = (url.host ?? "").lowercased().replacingOccurrences(of: "www.", with: "")
        let parts = url.path.split(separator: "/").map(String.init)

        if host == "github.com", parts.count >= 2 {
            let owner = parts[0], repo = parts[1].replacingOccurrences(of: ".git", with: "")
            if parts.count >= 4, parts[2] == "tree" || parts[2] == "blob" {
                let ref = parts[3]
                var path = parts.dropFirst(4).joined(separator: "/")
                if path.hasSuffix("SKILL.md") { path = String(path.dropLast("SKILL.md".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
                if looksLikeSkill(repo: repo, path: path) || parts.last == "SKILL.md" {
                    return .skill(source: "\(owner)/\(repo)", path: path, ref: ref, url: url)
                }
                return .repository(owner: owner, name: repo, url: url)
            }
            if parts.count == 2, looksLikeSkill(repo: repo, path: "") {
                return .skill(source: "\(owner)/\(repo)", path: "", ref: "HEAD", url: url)
            }
            return .repository(owner: owner, name: repo, url: url)
        }
        if host == "skills.sh", parts.count >= 3 {
            return .skill(source: "\(parts[0])/\(parts[1])", path: parts.dropFirst(2).joined(separator: "/"), ref: "HEAD", url: url)
        }
        if isVideo(host: host, url: url) {
            return .videoLink(url, moment: moment(in: url))
        }
        return .website(url)
    }

    static func looksLikeSkill(repo: String, path: String) -> Bool {
        repo.lowercased().contains("skill") || path.lowercased().contains("skill")
    }

    public static func parseURL(_ text: String) -> URL? {
        guard !text.contains(" "), !text.contains("\n") else { return nil }
        var candidate = text
        if !candidate.lowercased().hasPrefix("http://") && !candidate.lowercased().hasPrefix("https://") {
            // A bare domain such as clay.com is a link; a single word is a name.
            guard candidate.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)+(/.*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            candidate = "https://" + candidate
        }
        guard let url = URL(string: candidate), let host = url.host, host.contains(".") else { return nil }
        return url
    }

    static func isVideo(host: String, url: URL) -> Bool {
        if ["youtube.com", "m.youtube.com", "youtu.be", "vimeo.com", "player.vimeo.com"].contains(host) { return true }
        return ["mp4", "webm", "mov", "m4v"].contains(url.pathExtension.lowercased())
    }

    /// Reads `t=102`, `t=1m42s` or `#t=102` into "1:42".
    public static func moment(in url: URL) -> String? {
        var value: String?
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            value = items.first { $0.name == "t" || $0.name == "start" }?.value
        }
        if value == nil, let fragment = url.fragment, fragment.hasPrefix("t=") { value = String(fragment.dropFirst(2)) }
        guard let v = value, let seconds = seconds(from: v) else { return nil }
        return format(seconds: seconds)
    }

    public static func seconds(from value: String) -> Int? {
        if let n = Int(value) { return n }
        if let d = Double(value) { return Int(d) }
        var total = 0, number = "", matched = false
        for ch in value.lowercased() {
            if ch.isNumber { number.append(ch); continue }
            guard let n = Int(number) else { return nil }
            switch ch {
            case "h": total += n * 3600
            case "m": total += n * 60
            case "s": total += n
            default: return nil
            }
            number = ""; matched = true
        }
        if let n = Int(number) { total += n }
        return matched || !number.isEmpty ? total : nil
    }

    public static func format(seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// A readable title for a link before the page has told us its own.
    public static func fallbackTitle(for url: URL) -> String {
        let host = (url.host ?? url.absoluteString).replacingOccurrences(of: "www.", with: "")
        let base = host.split(separator: ".").first.map(String.init) ?? host
        return base.prefix(1).uppercased() + base.dropFirst()
    }
}
