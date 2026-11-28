import Foundation

public struct BackupReport: Codable, Equatable, Sendable {
    public var folder: String
    public var references: Int
    public var files: Int
    public var skipped: [String]
    public var mismatched: [String]
}

/// Export writes every reference folder plus a digest list; restore copies them back and checks each digest.
public enum Backup {
    static func files(under dir: URL) -> [String] {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        var out: [String] = []
        for case let url as URL in e where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            out.append(String(url.standardizedFileURL.path.dropFirst(dir.standardizedFileURL.path.count + 1)))
        }
        return out.sorted()
    }

    public static func export(_ library: Library, to parent: URL, now: Date = Date()) throws -> BackupReport {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HHmmss"
        let dest = parent.appendingPathComponent("Taste export \(f.string(from: now))", isDirectory: true)
        let refs = dest.appendingPathComponent("references", isDirectory: true)
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: library.referencesDir, to: refs)
        var digests: [String: String] = [:]
        for path in files(under: refs) { digests[path] = try sha256Hex(fileAt: refs.appendingPathComponent(path)) }
        try JSON.encoder.encode(digests).write(to: dest.appendingPathComponent("digests.json"), options: .atomic)
        let count = (try? FileManager.default.contentsOfDirectory(atPath: refs.path).filter { !$0.hasPrefix(".") }.count) ?? 0
        return BackupReport(folder: dest.path, references: count, files: digests.count, skipped: [], mismatched: [])
    }

    public static func restore(from export: URL, into library: Library) throws -> BackupReport {
        let refs = export.appendingPathComponent("references", isDirectory: true)
        let digests = try JSON.decoder.decode([String: String].self, from: Data(contentsOf: export.appendingPathComponent("digests.json")))
        var mismatched: [String] = []
        for (path, digest) in digests where (try? sha256Hex(fileAt: refs.appendingPathComponent(path))) != digest { mismatched.append(path) }
        guard mismatched.isEmpty else {
            return BackupReport(folder: export.path, references: 0, files: 0, skipped: [], mismatched: mismatched)
        }
        var restored = 0, skipped: [String] = []
        for id in try FileManager.default.contentsOfDirectory(atPath: refs.path) where !id.hasPrefix(".") {
            let target = library.folder(id)
            if FileManager.default.fileExists(atPath: target.path) { skipped.append(id); continue }
            try FileManager.default.copyItem(at: refs.appendingPathComponent(id), to: target)
            restored += 1
        }
        library.reload()
        return BackupReport(folder: export.path, references: restored, files: digests.count, skipped: skipped, mismatched: [])
    }
}
