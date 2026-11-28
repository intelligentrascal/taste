import AppKit
import TasteCore

/// Receives saves from the browser add-on over loopback. The link is written on the first request;
/// pictures arrive afterwards and can fail without losing it.
@MainActor
final class BrowserSaves {
    let library: Library
    let api: TasteAPI
    let devMode: Bool
    struct Session { var id: String; var via: String; var slices: [Capturing.SliceInput] = [] }
    var sessions: [String: Session] = [:]

    init(library: Library, api: TasteAPI, devMode: Bool) {
        self.library = library; self.api = api; self.devMode = devMode
    }

    static let frontmostNames = [
        "company.thebrowser.Browser": "arc", "com.google.Chrome": "chrome", "com.brave.Browser": "brave", "org.mozilla.firefox": "firefox",
    ]

    func allowed(_ origin: String?) -> Bool {
        guard let o = origin else { return devMode }
        if o.hasPrefix("chrome-extension://") || o.hasPrefix("moz-extension://") { return true }
        return devMode && o.hasPrefix("http://127.0.0.1:47811")
    }

    func cors(_ r: HTTPResponse, _ origin: String?) -> HTTPResponse {
        var r = r
        if let o = origin, allowed(o) {
            r.headers["Access-Control-Allow-Origin"] = o
            r.headers["Access-Control-Allow-Methods"] = "POST, GET, OPTIONS"
            r.headers["Access-Control-Allow-Headers"] = "Content-Type"
        }
        return r
    }

    func handle(_ req: HTTPRequest) async -> HTTPResponse {
        if req.method == "OPTIONS" { return cors(HTTPResponse(status: 204, body: Data()), req.origin) }
        guard allowed(req.origin) else { return .text("Only the Save to Taste add-on may call Taste.", status: 403) }
        do {
            return cors(try await route(req), req.origin)
        } catch {
            return cors(.json(["error": error.localizedDescription], status: 400), req.origin)
        }
    }

    func decodeImage(_ dataUrl: String?) -> Data? {
        guard let s = dataUrl, let comma = s.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(s[s.index(after: comma)...]))
    }

    func route(_ req: HTTPRequest) async throws -> HTTPResponse {
        let parts = req.path.split(separator: "/").map(String.init)
        let body = req.json()
        if req.method == "GET", req.path == "/v1/hello" { return .json(["app": "Taste", "version": "0.1.0"]) }
        if devMode, req.method == "POST", parts.count == 2, parts[0] == "api" {
            let result = try await api.call(parts[1], body)
            return .json(["result": result])
        }
        guard req.method == "POST", parts.first == "v1", parts.count >= 2, parts[1] == "saves" else { return .text("Not found", status: 404) }

        if parts.count == 2 {
            guard let raw = body["url"] as? String, let url = URL(string: raw), ["http", "https"].contains(url.scheme ?? "") else {
                throw APIError(message: "Taste saves web pages only; this tab has no web address.")
            }
            var via = (body["via"] as? String) ?? "browser"
            if via == "chromium", let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, let name = Self.frontmostNames[bundle] { via = name }
            let now = Date()
            let title = (body["title"] as? String).map(TasteAPI.shortTitle) ?? ""
            var ref = Reference(id: Library.newId(at: now), kind: .website, title: title.isEmpty ? Links.fallbackTitle(for: url) : title,
                                url: url.absoluteString, savedAt: now, savedFrom: via)
            ref.description = (body["description"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            if let a = body["assets"] as? [String: Any] {
                var pa = TasteAPI.assets(from: ["assets": a["candidates"] ?? []])
                if (a["state"] as? String) == "blocked" { pa = PageAssets(state: .blocked, detail: a["detail"] as? String, candidates: []) }
                ref.pageAssets = pa
            }
            let session = Library.newId(at: now)
            ref.captures.append(Capture(id: "pending-\(session)", kind: .wholePage, file: nil, takenAt: now, width: nil, height: nil, state: .pending, detail: nil, via: via, session: session))
            try library.create(ref)
            sessions[session] = Session(id: ref.id, via: via)
            api.changed(ref.id)
            return .json(["id": ref.id, "session": session])
        }
        let id = parts[2]
        guard let sessionId = body["session"] as? String, var s = sessions[sessionId], s.id == id else { throw APIError(message: "Unknown save session") }
        switch parts.count > 3 ? parts[3] : "" {
        case "visible":
            if let data = decodeImage(body["dataUrl"] as? String), let size = Imaging.size(of: data) {
                try library.addCapture(to: id, kind: .visible, data: data, ext: "png", via: s.via, session: sessionId, width: size.0, height: size.1, state: .complete, detail: nil, scrollY: body["scrollY"] as? Int)
            } else {
                try library.addCapture(to: id, kind: .visible, data: nil, ext: "png", via: s.via, session: sessionId, width: nil, height: nil, state: .failed,
                                       detail: (body["error"] as? String) ?? "The browser gave no picture.")
            }
            api.changed(id)
            return .json(["ok": true])
        case "slice":
            guard let data = decodeImage(body["dataUrl"] as? String) else { throw APIError(message: "Slice without a picture") }
            s.slices.append(.init(data: data, y: (body["y"] as? Int) ?? 0))
            sessions[sessionId] = s
            return .json(["ok": true, "slices": s.slices.count])
        case "finish":
            sessions[sessionId] = nil
            try library.update(id) { $0.captures.removeAll { $0.id == "pending-\(sessionId)" } }
            let capture: Capture
            if let error = body["error"] as? String {
                capture = try library.addCapture(to: id, kind: .wholePage, data: nil, ext: "png", via: s.via, session: sessionId, width: nil, height: nil, state: .failed, detail: error)
            } else {
                capture = try Capturing.storeWholePage(library: library, id: id, session: sessionId, via: s.via, cssWidth: (body["cssWidth"] as? Int) ?? 0,
                                                      pageHeight: (body["pageHeight"] as? Int) ?? 0, slices: s.slices, failedSlices: (body["failedSlices"] as? Int) ?? 0)
            }
            api.changed(id)
            api.startLabels(id)
            let summary = capture.state == .complete ? "whole page kept" : (capture.detail ?? capture.state.rawValue)
            return .json(["state": capture.state.rawValue, "summary": summary, "height": capture.height ?? 0])
        default:
            return .text("Not found", status: 404)
        }
    }
}
