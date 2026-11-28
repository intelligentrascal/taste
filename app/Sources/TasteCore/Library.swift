import Foundation
import CryptoKit

public enum TasteError: Error, LocalizedError {
    case notFound(String)
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .notFound(let s): return "Not found: \(s)"
        case .invalid(let s): return s
        }
    }
}

enum JSON {
    static let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(dateFormatter.string(from: date))
        }
        return e
    }

    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = dateFormatter.date(from: s) ?? ISO8601DateFormatter().date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Bad date \(s)"))
        }
        return d
    }
}

public func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

public func sha256Hex(fileAt url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hasher = SHA256()
    while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

public enum FileKinds {
    static let image = ["png", "jpg", "jpeg", "gif", "webp", "heic", "avif", "svg", "tif", "tiff", "bmp"]
    static let video = ["mp4", "mov", "m4v", "webm"]
    static let font = ["ttf", "otf", "woff", "woff2"]
    static let html = ["html", "htm"]
    static let code = ["js", "jsx", "ts", "tsx", "mjs", "css", "scss", "swift", "py", "rs", "go", "vue", "svelte", "json", "glsl", "frag", "vert", "rb", "kt", "java", "c", "h", "cpp", "md", "txt", "sh", "yaml", "yml", "toml"]

    public static func kind(forExtension ext: String) -> ReferenceKind {
        let e = ext.lowercased()
        if image.contains(e) { return .image }
        if video.contains(e) { return .video }
        if font.contains(e) { return .font }
        if html.contains(e) { return .html }
        if code.contains(e) { return .code }
        return .file
    }

    public static func contentType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "heic": return "image/heic"
        case "avif": return "image/avif"
        case "svg": return "image/svg+xml"
        case "tif", "tiff": return "image/tiff"
        case "bmp": return "image/bmp"
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "webm": return "video/webm"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "html", "htm": return "text/html"
        case "css": return "text/css"
        case "js", "mjs", "jsx": return "text/javascript"
        case "json": return "application/json"
        case "pdf": return "application/pdf"
        case "zip": return "application/zip"
        default:
            return code.contains(ext.lowercased()) ? "text/plain" : "application/octet-stream"
        }
    }
}

/// The private library: one folder per reference holding `reference.json`, the original and its captures.
/// Everything is an ordinary file so the captain can back it up, export it and restore it without Taste.
public final class Library: @unchecked Sendable {
    public let root: URL
    private let lock = NSLock()
    private var cache: [String: Reference] = [:]
    private var loaded = false

    public var referencesDir: URL { root.appendingPathComponent("Library/references", isDirectory: true) }
    public var sharesDir: URL { root.appendingPathComponent("Shares", isDirectory: true) }
    public var stateDir: URL { root.appendingPathComponent("State", isDirectory: true) }

    public init(root: URL) {
        self.root = root
        try? FileManager.default.createDirectory(at: referencesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: sharesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
    }

    /// `TASTE_HOME` points tests and checks at a disposable library; the captain's library lives in Application Support.
    public static func defaultRoot() -> URL {
        if let home = ProcessInfo.processInfo.environment["TASTE_HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Taste", isDirectory: true)
    }

    public static func newId(at date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let letters = Array("abcdefghijkmnpqrstuvwxyz23456789")
        let suffix = String((0..<6).map { _ in letters.randomElement()! })
        return "\(f.string(from: date))-\(suffix)"
    }

    public func folder(_ id: String) -> URL { referencesDir.appendingPathComponent(id, isDirectory: true) }

    public func fileURL(_ id: String, _ relative: String) throws -> URL {
        let base = folder(id).standardizedFileURL
        let url = base.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/") else { throw TasteError.invalid("Path leaves the reference folder") }
        return url
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let fm = FileManager.default
        guard let ids = try? fm.contentsOfDirectory(atPath: referencesDir.path) else { return }
        for id in ids where !id.hasPrefix(".") {
            let file = folder(id).appendingPathComponent("reference.json")
            if let data = try? Data(contentsOf: file), let ref = try? JSON.decoder.decode(Reference.self, from: data) {
                cache[ref.id] = ref
            }
        }
    }

    public func reload() {
        lock.lock(); defer { lock.unlock() }
        cache = [:]; loaded = false; loadIfNeeded()
    }

    public func all() -> [Reference] {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        return cache.values.sorted { $0.savedAt > $1.savedAt }
    }

    public func get(_ id: String) -> Reference? {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        return cache[id]
    }

    private func write(_ ref: Reference) throws {
        let dir = folder(ref.id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSON.encoder.encode(ref)
        try data.write(to: dir.appendingPathComponent("reference.json"), options: .atomic)
        cache[ref.id] = ref
    }

    /// Writes the reference before anything else runs, so a failed capture or label never loses the original.
    @discardableResult
    public func create(_ ref: Reference) throws -> Reference {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        try write(ref)
        return ref
    }

    @discardableResult
    public func update(_ id: String, _ change: (inout Reference) throws -> Void) throws -> Reference {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        guard var ref = cache[id] else { throw TasteError.notFound(id) }
        try change(&ref)
        try write(ref)
        return ref
    }

    public func delete(_ id: String) throws {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        guard cache[id] != nil else { throw TasteError.notFound(id) }
        try FileManager.default.removeItem(at: folder(id))
        cache[id] = nil
    }

    public func children(of id: String) -> [Reference] {
        all().filter { $0.parent == id }
    }

    /// Stores bytes inside a reference folder and returns the stored record.
    public func store(_ data: Data, in id: String, subfolder: String, name: String, contentType: String) throws -> StoredFile {
        let safe = Library.safeFileName(name)
        let relative = "\(subfolder)/\(safe)"
        let url = try fileURL(id, relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        return StoredFile(file: relative, name: name, bytes: data.count, sha256: sha256Hex(data), contentType: contentType)
    }

    public func storeCopy(of source: URL, in id: String, subfolder: String) throws -> StoredFile {
        let name = source.lastPathComponent
        let relative = "\(subfolder)/\(Library.safeFileName(name))"
        let url = try fileURL(id, relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try FileManager.default.copyItem(at: source, to: url)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return StoredFile(file: relative, name: name, bytes: (attrs[.size] as? NSNumber)?.intValue ?? 0,
                          sha256: try sha256Hex(fileAt: url), contentType: FileKinds.contentType(forExtension: source.pathExtension))
    }

    public static func safeFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_. "))
        var out = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if out.isEmpty { out = "file" }
        return String(out.prefix(120))
    }

    // MARK: Saving originals

    /// Saves dropped or pasted files. The original is copied before any picture, label or lookup is made.
    public func importFile(_ source: URL, savedFrom: String, keepOffClaude: Bool = false, crewFind: CrewFind? = nil, now: Date = Date()) throws -> Reference {
        let kind = FileKinds.kind(forExtension: source.pathExtension)
        let title = source.deletingPathExtension().lastPathComponent
        var ref = Reference(id: Library.newId(at: now), kind: kind, title: title, savedAt: now, savedFrom: savedFrom)
        ref.keepOffClaude = keepOffClaude
        ref.crewFind = crewFind
        lock.lock(); loadIfNeeded(); lock.unlock()
        try FileManager.default.createDirectory(at: folder(ref.id), withIntermediateDirectories: true)
        ref.original = try storeCopy(of: source, in: ref.id, subfolder: "original")
        return try create(ref)
    }

    public func importData(_ data: Data, name: String, savedFrom: String, keepOffClaude: Bool = false, crewFind: CrewFind? = nil, now: Date = Date()) throws -> Reference {
        let ext = (name as NSString).pathExtension
        var ref = Reference(id: Library.newId(at: now), kind: FileKinds.kind(forExtension: ext), title: (name as NSString).deletingPathExtension, savedAt: now, savedFrom: savedFrom)
        ref.keepOffClaude = keepOffClaude
        ref.crewFind = crewFind
        lock.lock(); loadIfNeeded(); lock.unlock()
        ref.original = try store(data, in: ref.id, subfolder: "original", name: name, contentType: FileKinds.contentType(forExtension: ext))
        return try create(ref)
    }

    public func importPastedText(_ text: String, now: Date = Date()) throws -> Reference {
        var ref = Reference(id: Library.newId(at: now), kind: .text, title: "Pasted text", savedAt: now, savedFrom: "pasted text")
        ref.original = try store(Data(text.utf8), in: ref.id, subfolder: "original", name: "Pasted text.txt", contentType: "text/plain")
        return try create(ref)
    }

    public func pastedText(_ ref: Reference) -> String? {
        guard ref.kind == .text, let file = ref.original?.file, let url = try? fileURL(ref.id, file) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Adds a capture file to a reference without touching its other captures.
    @discardableResult
    public func addCapture(to id: String, kind: CaptureKind, data: Data?, ext: String, via: String, session: String,
                           width: Int?, height: Int?, state: CaptureState, detail: String?, scrollY: Int? = nil, now: Date = Date()) throws -> Capture {
        let captureId = "c" + Library.newId(at: now).replacingOccurrences(of: "-", with: "")
        var file: String?
        if let data = data {
            let stored = try store(data, in: id, subfolder: "captures", name: "\(captureId)-\(kind.rawValue).\(ext)", contentType: FileKinds.contentType(forExtension: ext))
            file = stored.file
        }
        let capture = Capture(id: captureId, kind: kind, file: file, takenAt: now, width: width, height: height, state: state, detail: detail, via: via, session: session, scrollY: scrollY)
        try update(id) { $0.captures.append(capture) }
        return capture
    }
}

/// Converts a Codable value to plain JSON objects for the interface bridge, with Taste's date format.
public func jsonObject<T: Encodable>(_ value: T) -> Any {
    guard let data = try? JSON.encoder.encode(value), let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return NSNull() }
    return obj
}

public func decodeJSON<T: Decodable>(_ type: T.Type, from object: Any) throws -> T {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
    return try JSON.decoder.decode(type, from: data)
}
