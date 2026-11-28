import Foundation
import UniformTypeIdentifiers

public struct CopyOption: Codable, Equatable, Sendable {
    /// "original", a capture id, "part-crop" or "part-context".
    public var id: String
    public var label: String
    public var file: String?
}

public struct ShareItem: Codable, Equatable, Sendable {
    public var id: String
    /// "whole" or "part".
    public var scope: String
    /// Which copy travels; nil means link only.
    public var copy: String?
    /// The evidence the captain was looking at when they pressed Share, shown as a hint and never picked for them.
    public var viewed: String?
}

public struct ShareRequest: Codable, Equatable, Sendable {
    public var items: [ShareItem]
    public var includeNotes: Bool
    public var message: String
    /// The captain confirms they may pass the chosen copies on. A source link alone is not a grant of reuse rights.
    public var permissionConfirmed: Bool
}

public struct ShareCopy: Codable, Equatable, Sendable {
    public var letter: String
    public var fileName: String
    public var label: String
    public var referenceId: String
    public var source: String
    public var bytes: Int?
    public var sha256: String?
}

public struct SharePreview: Codable, Equatable, Sendable {
    public var text: String
    public var copies: [ShareCopy]
    public var problems: [String]
}

public struct PreparedShare: Codable, Equatable, Sendable {
    public var folder: String
    public var textFile: String
    public var text: String
    public var copies: [ShareCopy]
}

public enum Sharing {
    static let day: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "d MMM yyyy"; return f
    }()

    static func captureLabel(_ c: Capture) -> String {
        var s: String
        switch c.kind {
        case .visible: s = "Visible screen"
        case .wholePage: s = c.state == .complete ? "Whole page" : "Whole page, incomplete"
        case .scrollStill: s = "Scroll still at \(Capturing.px(c.scrollY ?? 0)) px"
        case .motion: s = "Motion recording"
        }
        if let d = c.detail, c.state != .complete { s += ": \(d)" }
        return s + " · captured \(day.string(from: c.takenAt))"
    }

    public static func options(for r: Reference) -> [CopyOption] {
        var out: [CopyOption] = []
        if let o = r.original { out.append(CopyOption(id: "original", label: r.kind == .asset ? "\(r.asset?.format ?? "File") file" : "Original file · \(o.name)", file: o.file)) }
        if let p = r.part, r.captures.contains(where: { $0.id == p.captureId && $0.file != nil }) {
            out.append(CopyOption(id: "part-crop", label: "Marked part only: \(p.label)", file: nil))
            out.append(CopyOption(id: "part-context", label: "Marked part with the surrounding screen", file: nil))
        }
        for c in r.captures.sorted(by: { ($0.takenAt, $0.scrollY ?? 0) > ($1.takenAt, $1.scrollY ?? 0) }) where c.file != nil {
            out.append(CopyOption(id: c.id, label: captureLabel(c), file: c.file))
        }
        return out
    }

    static func slug(_ s: String) -> String {
        let lowered = s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return String(lowered.prefix(6).joined(separator: "-").prefix(48))
    }

    static func letter(_ i: Int) -> String {
        i < 26 ? String(UnicodeScalar(65 + i)!) : "Z\(i - 25)"
    }

    struct Plan { var copy: ShareCopy; var ref: Reference; var option: CopyOption; var ext: String }

    static func plan(_ request: ShareRequest, library: Library) throws -> ([Reference], [Plan], [String]) {
        var refs: [Reference] = [], plans: [Plan] = [], problems: [String] = []
        for item in request.items {
            guard let r = library.get(item.id) else { throw TasteError.notFound(item.id) }
            refs.append(r)
            guard let copyId = item.copy else { continue }
            guard let option = options(for: r).first(where: { $0.id == copyId }) else {
                problems.append("Choose which file to include for \(r.title)."); continue
            }
            let ext: String
            if copyId.hasPrefix("part-") { ext = "png" }
            else { ext = ((option.file ?? "") as NSString).pathExtension.lowercased() }
            let letter = letter(plans.count)
            let name = "\(letter)-\(slug(r.title))-\(slug(copyId == "original" ? "original" : option.label.components(separatedBy: " · ")[0])).\(ext)"
            plans.append(Plan(copy: ShareCopy(letter: letter, fileName: name, label: "\(r.title) · \(option.label)", referenceId: r.id, source: copyId, bytes: nil, sha256: nil), ref: r, option: option, ext: ext))
        }
        if !plans.isEmpty && !request.permissionConfirmed {
            problems.append("Confirm you have permission to pass on the copies, or share links only.")
        }
        if request.items.isEmpty { problems.append("Choose at least one reference to share.") }
        return (refs, plans, problems)
    }

    static func text(_ request: ShareRequest, refs: [Reference], copies: [ShareCopy], now: Date) -> String {
        var blocks: [String] = []
        blocks.append("From Taste · \(refs.count) reference\(refs.count == 1 ? "" : "s") · \(day.string(from: now))\nOnly these were shared. The library itself is not shared.")
        for (r, item) in zip(refs, request.items) {
            var lines = ["\(r.title)\(r.url.map { " · \($0)" } ?? "")"]
            lines.append("Kind: \(r.kind.label)\(r.crewFind.map { " · crew find from \($0.from)" } ?? "")")
            if item.scope == "part", let p = r.part { lines.append("Scope: only this part: \(p.label)") } else { lines.append("Scope: whole reference") }
            if let m = r.moment { lines.append("Moment: \(m)") }
            if let s = r.skill {
                if let commit = s.commit { lines.append("Skill version: \(s.source)\(s.path.isEmpty ? "" : " / \(s.path)") at commit \(commit)") }
                else { lines.append("Skill version: \(s.source) at \(s.ref) (the exact commit could not be read when saved)") }
                if let pinned = s.pinnedURL { lines.append("Use exactly: \(pinned)") }
            }
            if let repo = r.repository, let d = repo.description, !d.isEmpty { lines.append("Description: \(d)") }
            else if let d = r.description, !d.isEmpty { lines.append("Description: \(d)") }
            if r.kind == .name { lines.append("Name only: no source was saved or guessed.") }
            if request.includeNotes, !r.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("Saved note: \(r.note.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            let mine = copies.filter { $0.referenceId == r.id }
            if mine.isEmpty { lines.append(r.url == nil ? "No copy included." : "No copy included; open the link.") }
            for c in mine {
                let digest = c.sha256.map { " · SHA-256 \($0.prefix(12))" } ?? ""
                lines.append("Copy \(c.letter): \(c.fileName) · \(c.label.components(separatedBy: " · ").dropFirst().joined(separator: " · "))\(digest)")
            }
            blocks.append(lines.joined(separator: "\n"))
        }
        let message = request.message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !message.isEmpty { blocks.append("Message: \(message)") }
        return blocks.joined(separator: "\n\n")
    }

    static func bytes(for plan: Plan, library: Library) throws -> Data {
        let r = plan.ref
        if plan.option.id.hasPrefix("part-"), let p = r.part, let c = r.captures.first(where: { $0.id == p.captureId }), let f = c.file {
            guard let img = Imaging.load(url: try library.fileURL(r.id, f)) else { throw TasteError.invalid("The marked picture could not be read.") }
            let out = plan.option.id == "part-crop" ? Imaging.crop(img, x: p.x, y: p.y, width: p.width, height: p.height)
                                                    : Imaging.outlined(img, x: p.x, y: p.y, width: p.width, height: p.height)
            guard let o = out, let data = Imaging.encode(o) else { throw TasteError.invalid("The marked part could not be cut out.") }
            return data
        }
        guard let f = plan.option.file else { throw TasteError.invalid("Nothing to copy for \(r.title).") }
        return try Data(contentsOf: try library.fileURL(r.id, f))
    }

    /// Shows exactly the outgoing text and copies. Nothing is written.
    public static func preview(_ request: ShareRequest, library: Library, now: Date = Date()) throws -> SharePreview {
        let (refs, plans, problems) = try plan(request, library: library)
        let copies = plans.map { $0.copy }
        return SharePreview(text: text(request, refs: refs, copies: copies, now: now), copies: copies, problems: problems)
    }

    /// Writes the text and only the chosen copies into a new folder outside the library. It sends nothing.
    public static func prepare(_ request: ShareRequest, library: Library, now: Date = Date()) throws -> PreparedShare {
        let (refs, plans, problems) = try plan(request, library: library)
        if let first = problems.first { throw TasteError.invalid(first) }
        let stamp: String = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"; return f.string(from: now) }()
        let title = refs.first.map { slug($0.title) } ?? "share"
        let folder = library.sharesDir.appendingPathComponent("\(stamp) \(title)\(refs.count > 1 ? " and \(refs.count - 1) more" : "")", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var copies: [ShareCopy] = []
        for p in plans {
            let data = try bytes(for: p, library: library)
            try data.write(to: folder.appendingPathComponent(p.copy.fileName), options: .atomic)
            var c = p.copy; c.bytes = data.count; c.sha256 = sha256Hex(data)
            copies.append(c)
        }
        let body = text(request, refs: refs, copies: copies, now: now)
        let textFile = folder.appendingPathComponent("share.txt")
        try body.write(to: textFile, atomically: true, encoding: .utf8)
        return PreparedShare(folder: folder.path, textFile: textFile.path, text: body, copies: copies)
    }
}
