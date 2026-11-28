import AppKit
import CoreText
import UniformTypeIdentifiers
import TasteCore

struct APIError: Error, LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Every interface action goes through `call`, from the window's bridge or, in a check run, the loopback server.
@MainActor
final class TasteAPI {
    let library: Library
    let labeler: Labeler
    let capturer: SiteCapturer
    var notify: (_ event: [String: Any]) -> Void = { _ in }
    var vocabulary: [VocabularyWord]
    var guide: [GuideArea] = []
    var pasteboard: NSPasteboard { checkPasteboard ?? .general }
    var checkPasteboard: NSPasteboard?
    private var pendingManualSave: (token: String, inputs: [ManualInput])?

    init(library: Library, labeler: Labeler, capturer: SiteCapturer, vocabulary: [VocabularyWord]) {
        self.library = library; self.labeler = labeler; self.capturer = capturer; self.vocabulary = vocabulary
    }

    func changed(_ id: String?) { notify(["type": "changed", "id": id ?? ""]) }

    // MARK: Dispatch

    func call(_ method: String, _ p: [String: Any]) async throws -> Any {
        switch method {
        case "state": return state()
        case "list": return list(p)
        case "guide": return jsonObject(guide)
        case "get": return try get(str(p, "id"))
        case "saveName":
            let name = try str(p, "text")
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw APIError(message: "Type a name first.") }
            return saveManual([.name(name)])
        case "chooseFiles": return chooseFiles()
        case "paste": return paste(from: pasteboard)
        case "retryManualSave":
            guard let pending = pendingManualSave, pending.token == (p["token"] as? String) else {
                throw APIError(message: "That save is no longer available to retry.")
            }
            return saveManual(pending.inputs)
        case "update": return try update(p)
        case "captureAgain": return try captureAgain(str(p, "id"))
        case "markPart": return try markPart(p)
        case "keepAssets": return try await keepAssets(p)
        case "delete": try library.delete(str(p, "id")); changed(nil); return ["ok": true]
        case "sharePreview": return jsonObject(try Sharing.preview(try decodeJSON(ShareRequest.self, from: p["request"] ?? [:]), library: library))
        case "sharePrepare": return jsonObject(try Sharing.prepare(try decodeJSON(ShareRequest.self, from: p["request"] ?? [:]), library: library))
        case "suggest": return suggest(p)
        case "labelSettings": return labelSettings(p)
        case "labelNow":
            let id = try str(p, "id")
            guard let ref = library.get(id), !ref.keepOffClaude else { throw APIError(message: "This reference cannot be sent to Claude.") }
            guard labeler.settings().enabled else { throw APIError(message: "Turn on craft words in Settings to ask Claude.") }
            startLabels(id)
            return ["ok": true]
        case "copyText": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(try str(p, "text"), forType: .string); return ["ok": true]
        case "reveal": NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: try str(p, "path"))]); return ["ok": true]
        case "openExternal":
            guard let u = URL(string: try str(p, "url")), ["http", "https"].contains(u.scheme ?? "") else { throw APIError(message: "Only web links open outside Taste.") }
            NSWorkspace.shared.open(u); return ["ok": true]
        case "export": return try exportLibrary()
        case "restore": return try restoreLibrary()
        default: throw APIError(message: "Unknown action \(method)")
        }
    }

    func str(_ p: [String: Any], _ k: String) throws -> String {
        guard let s = p[k] as? String, !s.isEmpty else { throw APIError(message: "Missing \(k)") }
        return s
    }

    // MARK: Reading

    func summary(_ r: Reference) -> [String: Any] {
        var out: [String: Any] = [
            "id": r.id, "kind": r.kind.rawValue, "kindLabel": r.kind == .asset ? (r.asset?.assetKind.capitalized ?? "Asset") : r.kind.label,
            "title": r.title, "savedAt": jsonObject(r.savedAt), "status": status(r), "description": r.description ?? "",
        ]
        out["preview"] = preview(r)
        if let u = r.url { out["url"] = u }
        if let c = r.crewFind { out["crewFind"] = c.from }
        if let p = r.parent { out["parent"] = p }
        return out
    }

    func preview(_ r: Reference) -> [String: Any] {
        let file = { (f: String) in "taste://app/file/\(r.id)/\(f)" }
        switch CardPreview.of(r, in: library) {
        case .clip(let f): return ["kind": "clip", "src": file(f)]
        case .animatedPicture(let f): return ["kind": "animated", "src": file(f)]
        case .picture(let f): return ["kind": "picture", "src": file(f)]
        case .specimen(let f, let family): return ["kind": "specimen", "src": file(f), "family": family]
        case .page(let f): return ["kind": "page", "src": file(f)]
        case .excerpt(let text): return ["kind": "excerpt", "text": text]
        case .none: return ["kind": "none"]
        }
    }

    func status(_ r: Reference) -> String {
        switch r.kind {
        case .website, .repository:
            if let w = r.latest(.wholePage) {
                switch w.state {
                case .complete: return "Dated capture"
                case .incomplete: return "Partial capture"
                case .failed: return r.latest(.visible)?.file != nil ? "First screen only" : "Link kept · capture failed"
                case .pending:
                    // A browser that closed or crashed mid-save never sends its finish; after ten minutes the save
                    // is reported as stopped instead of capturing forever.
                    guard Date().timeIntervalSince(w.takenAt) > 600 else { return "Capturing" }
                    return r.latest(.visible)?.file != nil ? "First screen only · capture stopped" : "Link kept · capture stopped"
                }
            }
            if r.captures.contains(where: { $0.state == .pending }) { return "Capturing" }
            if r.latest(.visible)?.file != nil { return "First screen only" }
            return r.captures.isEmpty ? "Link kept · picture pending" : "Link kept · capture failed"
        case .videoLink: return r.moment.map { "Moment \($0) · opens outside" } ?? "Opens outside"
        case .video: return "Plays here"
        case .font: return "Font sample"
        case .html: return "Shown without scripts"
        case .skill: return r.skill?.commit != nil ? "Version kept" : "Version not resolved"
        case .name: return "Name only"
        case .asset: return "\(r.asset?.format ?? "File") · from a saved page"
        case .image: return r.crewFind != nil ? "Crew find" : (CardPreview.of(r, in: library).moves ? "Moving picture" : "Picture")
        case .code: return "Code"
        case .text: return "Pasted text"
        case .file: return "File"
        }
    }

    func state() -> [String: Any] {
        ["count": library.all().count, "labels": jsonObject(labeler.settings()), "port": 47811, "libraryPath": library.root.path]
    }

    func list(_ p: [String: Any]) -> [String: Any] {
        let all = library.all()
        let f = (p["filter"] as? [String: Any]) ?? [:]
        let filter = LibraryFilter(kinds: Set(((f["kind"] as? [String]) ?? []).compactMap(ReferenceKind.init(rawValue:))),
                                   traits: Set(((f["trait"] as? [String]) ?? []).compactMap(FilterTrait.init(rawValue:))),
                                   labels: Set((f["label"] as? [String]) ?? []))
        let result = Search.run((p["query"] as? String) ?? "", in: all, filter: filter, pastedText: library.pastedText)
        let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let items: [[String: Any]] = result.hits.compactMap { hit in
            guard let r = byId[hit.id] else { return nil }
            var s = summary(r)
            s["reasons"] = hit.reasons; s["matched"] = hit.matched; s["of"] = hit.of
            return s
        }
        let pills = Filters.pills(for: all).map { ["group": $0.group, "value": $0.value, "label": $0.label, "count": $0.count] as [String: Any] }
        return ["items": items, "tie": result.tie, "total": all.count, "pills": pills]
    }

    func get(_ id: String) throws -> [String: Any] {
        guard let r = library.get(id) else { throw APIError(message: "That reference is no longer in the library.") }
        var out = summary(r)
        out["reference"] = jsonObject(r)
        out["children"] = library.children(of: id).map(summary)
        if let p = r.parent, let parent = library.get(p) { out["parentTitle"] = parent.title }
        out["copyOptions"] = jsonObject(Sharing.options(for: r))
        out["fileBase"] = "taste://app/file/\(r.id)/"
        return out
    }

    // MARK: Saving

    func startLabels(_ id: String) {
        Task { await labeler.label(id); changed(id) }
    }

    private func saveLink(_ text: String) throws -> (Reference, duplicate: Bool) {
        if let u = Links.parseURL(text), let existing = library.all().first(where: { $0.url == u.absoluteString && $0.parent == nil }) {
            return (existing, true)
        }
        let thing = Links.classify(text)
        let now = Date()
        var ref: Reference
        switch thing {
        case .name:
            throw APIError(message: "This link could not be read.")
        case .website(let u):
            ref = Reference(id: Library.newId(at: now), kind: .website, title: Links.fallbackTitle(for: u), url: u.absoluteString, savedAt: now, savedFrom: "pasted link")
        case .repository(let owner, let name, let u):
            ref = Reference(id: Library.newId(at: now), kind: .repository, title: name, url: u.absoluteString, savedAt: now, savedFrom: "pasted link")
            ref.repository = RepositoryInfo(owner: owner, name: name, description: nil, defaultBranch: nil)
        case .skill(let source, let path, let gitRef, let u):
            let title = path.isEmpty ? String(source.split(separator: "/").last ?? "") : String(path.split(separator: "/").last ?? "")
            ref = Reference(id: Library.newId(at: now), kind: .skill, title: title, url: u.absoluteString, savedAt: now, savedFrom: "pasted link")
            ref.skill = SkillInfo(source: source, path: path, ref: gitRef, commit: nil, pinnedURL: nil)
        case .videoLink(let u, let moment):
            ref = Reference(id: Library.newId(at: now), kind: .videoLink, title: Links.fallbackTitle(for: u), url: u.absoluteString, savedAt: now, savedFrom: "pasted link")
            ref.moment = moment
        }
        try library.create(ref)
        let id = ref.id
        Task { await self.enrich(id) }
        return (ref, false)
    }

    /// Lookups and pictures run after the original is on disk; each failure leaves the saved link in place.
    func enrich(_ id: String) async {
        guard let r = library.get(id) else { return }
        let session = Library.newId()
        switch r.kind {
        case .website:
            _ = try? library.update(id) { $0.captures.append(Capture(id: "pending", kind: .wholePage, file: nil, takenAt: Date(), width: nil, height: nil, state: .pending, detail: nil, via: "taste", session: session)) }
            changed(id)
            let result = await capturer.capture(url: URL(string: r.url!)!, into: id, session: session)
            _ = try? library.update(id) { ref in
                ref.captures.removeAll { $0.id == "pending" }
                if let probe = result.probe {
                    if let t = probe["title"] as? String, !t.isEmpty { ref.title = Self.shortTitle(t) }
                    if let d = probe["description"] as? String, !d.isEmpty { ref.description = d }
                    ref.pageAssets = Self.assets(from: probe)
                } else {
                    ref.pageAssets = PageAssets(state: .blocked, detail: "The page could not be read for assets.", candidates: [])
                }
            }
        case .repository:
            if let repo = r.repository, let info = await Fetch.json("https://api.github.com/repos/\(repo.owner)/\(repo.name)") {
                _ = try? library.update(id) {
                    $0.repository?.description = info["description"] as? String
                    $0.repository?.defaultBranch = info["default_branch"] as? String
                    $0.description = info["description"] as? String
                }
            }
            _ = await capturer.capture(url: URL(string: r.url!)!, into: id, session: session, wantWholePage: false)
        case .skill:
            if var s = r.skill {
                var gitRef = s.ref
                if gitRef == "HEAD", let info = await Fetch.json("https://api.github.com/repos/\(s.source)") { gitRef = (info["default_branch"] as? String) ?? "main" }
                if let commit = await Fetch.json("https://api.github.com/repos/\(s.source)/commits/\(gitRef)"), let sha = commit["sha"] as? String {
                    s.commit = sha
                    s.pinnedURL = "https://github.com/\(s.source)/tree/\(sha)\(s.path.isEmpty ? "" : "/" + s.path)"
                }
                if let info = await Fetch.json("https://api.github.com/repos/\(s.source)") {
                    _ = try? library.update(id) { $0.description = info["description"] as? String }
                }
                _ = try? library.update(id) { $0.skill = s }
            }
        case .videoLink:
            if let u = r.url, let host = URL(string: u)?.host, host.contains("youtu") || host.contains("vimeo"),
               let enc = u.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                let endpoint = host.contains("vimeo") ? "https://vimeo.com/api/oembed.json?url=\(enc)" : "https://www.youtube.com/oembed?format=json&url=\(enc)"
                if let info = await Fetch.json(endpoint) {
                    _ = try? library.update(id) { $0.title = (info["title"] as? String) ?? $0.title; $0.description = info["author_name"].map { "By \($0)" } }
                    if let t = info["thumbnail_url"] as? String, let (data, _) = await Fetch.data(t), let size = Imaging.size(of: data) {
                        _ = try? library.addCapture(to: id, kind: .visible, data: data, ext: "jpg", via: "taste", session: session, width: size.0, height: size.1,
                                                state: .complete, detail: "Picture from the video's own preview, not from the saved moment")
                    }
                }
            } else if let u = r.url, let url = URL(string: u) {
                _ = await capturer.capture(url: url, into: id, session: session, wantWholePage: false)
            }
        default: break
        }
        changed(id)
    }

    static func shortTitle(_ t: String) -> String {
        let parts = t.components(separatedBy: CharacterSet(charactersIn: "|–—")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return String((parts.first ?? t).prefix(80))
    }

    static func assets(from probe: [String: Any]) -> PageAssets {
        let raw = (probe["assets"] as? [[String: Any]]) ?? []
        let candidates = raw.enumerated().compactMap { i, a -> AssetCandidate? in
            guard let url = a["url"] as? String else { return nil }
            return AssetCandidate(id: "a\(i)", url: url, kind: (a["kind"] as? String) ?? "image", format: (a["format"] as? String) ?? "Image",
                                  title: (a["title"] as? String) ?? "Asset", width: a["width"] as? Int, height: a["height"] as? Int,
                                  box: (a["box"] as? [String: Any]).flatMap { b in
                                      guard let x = b["x"] as? Int, let y = b["y"] as? Int, let w = b["w"] as? Int, let h = b["h"] as? Int else { return nil }
                                      return PageBox(x: x, y: y, w: w, h: h)
                                  })
        }
        return PageAssets(state: candidates.isEmpty ? .none : .found, detail: nil, candidates: candidates)
    }

    func saveManual(_ inputs: [ManualInput]) -> [String: Any] {
        var saved: [[String: String]] = [], duplicates: [[String: String]] = []
        var failed: [ManualInput] = [], unsupported: [String] = []
        for input in inputs {
            do {
                let ref: Reference
                switch input {
                case .link(let source):
                    let (link, duplicate) = try saveLink(source)
                    if duplicate {
                        duplicates.append(["id": link.id, "title": link.title])
                        continue
                    }
                    ref = link
                case .name(let name):
                    ref = try library.create(Reference(id: Library.newId(), kind: .name, title: name, savedAt: Date(), savedFrom: "typed"))
                case .text(let text): ref = try library.importPastedText(text)
                case .picture(let bytes, let name): ref = try library.importData(bytes, name: name, savedFrom: "pasted picture")
                case .file(let url, let source):
                    if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile != true {
                        unsupported.append(input.displayName)
                        continue
                    }
                    ref = try library.importFile(url, savedFrom: source)
                    if ref.kind == .font { describeFont(ref) }
                }
                saved.append(["id": ref.id, "title": library.get(ref.id)?.title ?? ref.title])
            } catch {
                failed.append(input)
            }
        }
        let token = failed.isEmpty ? "" : UUID().uuidString
        pendingManualSave = failed.isEmpty ? nil : (token, failed)
        return ["saved": saved, "duplicates": duplicates, "failed": failed.map(\.displayName), "unsupported": unsupported, "retryToken": token]
    }

    func describeFont(_ r: Reference) {
        guard let o = r.original, let url = try? library.fileURL(r.id, o.file),
              let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let d = descs.first else { return }
        let family = CTFontDescriptorCopyAttribute(d, kCTFontFamilyNameAttribute) as? String ?? r.title
        let style = CTFontDescriptorCopyAttribute(d, kCTFontStyleNameAttribute) as? String
        _ = try? library.update(r.id) { $0.font = FontInfo(family: family, style: style); $0.title = family + (style.map { " \($0)" } ?? "") }
    }

    func chooseFiles() -> [String: Any] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Save to Taste"
        guard panel.runModal() == .OK else { return ["cancelled": true] }
        return saveManual(panel.urls.map { .file($0, from: "chosen file") })
    }

    func paste(from pb: NSPasteboard) -> [String: Any] {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return saveManual(urls.map { .file($0, from: "pasted file") })
        }
        let timestamp = DateFormatter()
        timestamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let pictureName = "Pasted picture \(timestamp.string(from: Date()))"
        let supported = ["gif", "svg", "webp", "avif", "heic", "png", "jpeg", "jpg", "bmp", "tiff"]
        let images: [ManualInput] = (pb.pasteboardItems ?? []).enumerated().compactMap { index, item in
            // Prefer source formats, especially GIF, over the still image representations some apps also supply.
            for ext in supported {
                guard let format = UTType(filenameExtension: ext),
                      let bytes = item.data(forType: NSPasteboard.PasteboardType(format.identifier)), !bytes.isEmpty else { continue }
                return .picture(bytes, name: "\(pictureName)\(index == 0 ? "" : " \(index + 1)").\(ext)")
            }
            return nil
        }
        if !images.isEmpty { return saveManual(images) }
        if let text = pb.string(forType: .string) {
            let inputs = ManualInput.pastedText(text)
            if !inputs.isEmpty { return saveManual(inputs) }
        }
        return ["problem": "Paste a link, text, a picture or a file that Taste can keep."]
    }

    // MARK: Changing

    func update(_ p: [String: Any]) throws -> [String: Any] {
        let id = try str(p, "id")
        let r = try library.update(id) { ref in
            if let note = p["note"] as? String { ref.note = note }
            if let title = p["title"] as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty { ref.title = title }
            if let moment = p["moment"] as? String { ref.moment = moment.isEmpty ? nil : moment }
            if let off = p["keepOffClaude"] as? Bool {
                ref.keepOffClaude = off
                ref.labelState = off ? "Kept off Claude" : nil
            }
            if let word = p["removeLabel"] as? String {
                ref.labels.removeAll { $0.word == word }
                if !ref.removedLabels.contains(word) { ref.removedLabels.append(word) }
            }
            if let from = p["crewFrom"] as? String {
                let source = from.trimmingCharacters(in: .whitespacesAndNewlines)
                ref.crewFind = source.isEmpty ? nil : CrewFind(from: source)
            }
            if p["clearPart"] as? Bool == true { ref.part = nil }
        }
        changed(id)
        return try get(r.id)
    }

    func captureAgain(_ id: String) throws -> [String: Any] {
        guard let r = library.get(id), r.url != nil, [.website, .repository, .videoLink].contains(r.kind) else { throw APIError(message: "Only saved links can be captured again.") }
        Task { await enrich(id) }
        return ["ok": true]
    }

    func markPart(_ p: [String: Any]) throws -> [String: Any] {
        let id = try str(p, "id")
        let part = MarkedPart(label: (p["label"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Marked part", captureId: try str(p, "captureId"),
                              x: (p["x"] as? Double) ?? 0, y: (p["y"] as? Double) ?? 0, width: (p["width"] as? Double) ?? 0, height: (p["height"] as? Double) ?? 0)
        guard part.width > 0.01, part.height > 0.01 else { throw APIError(message: "Drag across the picture to mark a part.") }
        try library.update(id) { $0.part = part }
        changed(id)
        return try get(id)
    }

    /// Keeps only the picked candidates, each as its own reference linked to the page. The page capture is untouched.
    func keepAssets(_ p: [String: Any]) async throws -> [String: Any] {
        let id = try str(p, "id")
        let picked = Set((p["ids"] as? [String]) ?? [])
        guard let page = library.get(id), let found = page.pageAssets else { throw APIError(message: "This page has no asset list.") }
        guard !picked.isEmpty else { throw APIError(message: "Pick at least one asset.") }
        var kept: [String] = [], failed: [String] = []
        for c in found.candidates where picked.contains(c.id) {
            let fetched: (Data, String?)?
            if c.url.hasPrefix("data:image/svg+xml") {
                let body = c.url.components(separatedBy: ",").dropFirst().joined(separator: ",")
                fetched = (Data((body.removingPercentEncoding ?? body).utf8), "image/svg+xml")
            } else {
                fetched = await Fetch.data(c.url)
            }
            guard let (data, mime) = fetched, !data.isEmpty else { failed.append(c.title); continue }
            let ext = Self.extensionFor(format: c.format, mime: mime, url: c.url)
            let now = Date()
            var ref = Reference(id: Library.newId(at: now), kind: .asset, title: c.title, url: c.url.hasPrefix("data:") ? page.url : c.url, savedAt: now, savedFrom: "page asset")
            ref.parent = id
            ref.keepOffClaude = page.keepOffClaude
            ref.asset = AssetOrigin(sourceURL: c.url.hasPrefix("data:") ? (page.url ?? "") : c.url, format: ext.uppercased(), assetKind: c.kind)
            ref.description = "\(c.kind.capitalized) from \(page.title)"
            ref.original = try library.store(data, in: ref.id, subfolder: "original", name: "\(Library.safeFileName(c.title)).\(ext)", contentType: FileKinds.contentType(forExtension: ext))
            if c.kind == "font" { ref.kind = .asset }
            try library.create(ref)
            if c.kind == "font" { describeFont(ref) }
            kept.append(ref.id)
        }
        changed(id)
        return ["kept": kept, "failed": failed]
    }

    static func extensionFor(format: String, mime: String?, url: String) -> String {
        let f = format.lowercased()
        if ["png", "jpg", "jpeg", "gif", "webp", "avif", "svg", "mp4", "webm", "mov", "woff", "woff2", "ttf", "otf", "ico"].contains(f) { return f == "jpeg" ? "jpg" : f }
        switch mime?.split(separator: ";").first.map(String.init) ?? "" {
        case "image/png": return "png"
        case "image/jpeg": return "jpg"
        case "image/webp": return "webp"
        case "image/avif": return "avif"
        case "image/gif": return "gif"
        case "image/svg+xml": return "svg"
        case "video/mp4": return "mp4"
        case "font/woff2": return "woff2"
        default: return "bin"
        }
    }

    // MARK: Finding for a task

    func suggest(_ p: [String: Any]) -> [String: Any] {
        let ask = (p["ask"] as? String) ?? ""
        let result = Search.run(ask, in: library.all(), pastedText: library.pastedText)
        let byId = Dictionary(uniqueKeysWithValues: library.all().map { ($0.id, $0) })
        let items: [[String: Any]] = result.hits.prefix(8).compactMap { hit in
            guard let r = byId[hit.id] else { return nil }
            var s = summary(r); s["reasons"] = hit.reasons
            return s
        }
        return ["items": items]
    }

    func labelSettings(_ p: [String: Any]) -> [String: Any] {
        var s = labeler.settings()
        if let e = p["enabled"] as? Bool { s.enabled = e }
        if let l = p["dailyLimit"] as? Int { s.dailyLimit = max(0, min(200, l)) }
        labeler.save(s)
        return jsonObject(s) as? [String: Any] ?? [:]
    }

    // MARK: Backup

    func exportLibrary() throws -> [String: Any] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Export here"
        guard panel.runModal() == .OK, let dir = panel.url else { return ["cancelled": true] }
        return jsonObject(try Backup.export(library, to: dir)) as? [String: Any] ?? [:]
    }

    func restoreLibrary() throws -> [String: Any] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.prompt = "Restore"
        guard panel.runModal() == .OK, let dir = panel.url else { return ["cancelled": true] }
        let report = try Backup.restore(from: dir, into: library)
        changed(nil)
        return jsonObject(report) as? [String: Any] ?? [:]
    }
}

enum Fetch {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        c.httpAdditionalHeaders = ["User-Agent": "Taste/0.1 (Mac reference library)"]
        return URLSession(configuration: c)
    }()

    static func data(_ s: String, limit: Int = 200 * 1024 * 1024) async -> (Data, String?)? {
        guard let u = URL(string: s), ["http", "https"].contains(u.scheme ?? "") else { return nil }
        guard let (data, resp) = try? await session.data(from: u), let h = resp as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { return nil }
        guard data.count <= limit else { return nil }
        return (data, h.value(forHTTPHeaderField: "Content-Type"))
    }

    static func json(_ s: String) async -> [String: Any]? {
        guard let (d, _) = await data(s) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }
}
