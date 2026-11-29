import AppKit
import WebKit
import TasteCore

enum Resources {
    /// The bundle's Resources folder, or `TASTE_RESOURCES` while running from the build folder.
    static var root: URL {
        if let r = ProcessInfo.processInfo.environment["TASTE_RESOURCES"], !r.isEmpty { return URL(fileURLWithPath: r, isDirectory: true) }
        return Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")
    }
    static func text(_ name: String) -> String { (try? String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)) ?? "" }
}

enum ClaudeRunner {
    static func executable() -> String? {
        let env = ProcessInfo.processInfo.environment
        if let c = env["TASTE_CLAUDE"], !c.isEmpty { return c }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(home)/.claude/local/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// One bounded, tool-limited request: Claude may only read the one picture Taste names.
    static func run(prompt: String, imagePath: String?) async throws -> String {
        guard let exe = executable() else { throw APIError(message: "Claude is not installed on this Mac.") }
        var full = prompt
        if let img = imagePath { full += "\nThe saved picture is at \(img). Read it to see the reference." }
        return try await withCheckedThrowingContinuation { c in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            var args = ["-p", full, "--output-format", "text", "--no-session-persistence", "--model", "haiku"]
            if imagePath != nil { args += ["--tools", "Read", "--allowedTools", "Read"] } else { args += ["--tools", ""] }
            p.arguments = args
            p.currentDirectoryURL = FileManager.default.temporaryDirectory
            let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
            let timer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: timer)
            p.terminationHandler = { proc in
                timer.cancel()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                if proc.terminationStatus == 0 { c.resume(returning: String(decoding: data, as: UTF8.self)) }
                else { c.resume(throwing: APIError(message: "Claude stopped with status \(proc.terminationStatus)")) }
            }
            do { try p.run() } catch { c.resume(throwing: error) }
        }
    }
}

/// Serves the interface and library files to the window. The window itself never reaches the network; the one
/// exception is a page-asset preview, which Taste fetches itself and only for an asset listed on a saved page.
final class SchemeHandler: NSObject, WKURLSchemeHandler {
    let library: Library
    init(library: Library) { self.library = library }
    private var stopped = Set<ObjectIdentifier>()
    private let previews = NSCache<NSString, NSData>()

    private func fail(_ task: WKURLSchemeTask, _ url: URL) {
        task.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: [:])!)
        task.didReceive(Data()); task.didFinish()
    }

    /// `/preview/<reference>/<candidate>`: the asset as the page listed it, for the picker. Kept assets are read from disk instead.
    private func preview(_ task: WKURLSchemeTask, _ url: URL) {
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count == 3, let ref = library.get(parts[1]),
              let candidate = ref.pageAssets?.candidates.first(where: { $0.id == parts[2] }) else { return fail(task, url) }
        let key = candidate.url as NSString
        let deliver: (Data?, String?) -> Void = { [weak self] data, type in
            guard let self, !self.stopped.contains(ObjectIdentifier(task)) else { return }
            guard let data, !data.isEmpty, (type ?? "").hasPrefix("image/") || (type ?? "").hasPrefix("video/") else { return self.fail(task, url) }
            task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                            headerFields: ["Content-Type": type ?? "application/octet-stream", "Content-Length": String(data.count)])!)
            task.didReceive(data); task.didFinish()
        }
        if let cached = previews.object(forKey: key) { return deliver(cached as Data, previews.object(forKey: ("type:" + candidate.url) as NSString).map { String(decoding: $0 as Data, as: UTF8.self) }) }
        Task { @MainActor in
            let fetched = await Fetch.data(candidate.url, limit: 15 * 1024 * 1024)
            let type = fetched?.1?.split(separator: ";").first.map(String.init)
            if let (data, _) = fetched, let type {
                self.previews.setObject(data as NSData, forKey: key)
                self.previews.setObject(Data(type.utf8) as NSData, forKey: ("type:" + candidate.url) as NSString)
            }
            deliver(fetched?.0, type)
        }
    }

    static let stillStyle = "<style>*,*::before,*::after{animation-play-state:paused!important;transition:none!important}</style>"

    static func resolve(_ url: URL, library: Library) -> (URL, String)? {
        let parts = url.path.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
        guard let first = parts.first else { return nil }
        if first == "ui" {
            let rel = parts.dropFirst().joined(separator: "/")
            let base = Resources.root.appendingPathComponent("ui").standardizedFileURL
            let file = base.appendingPathComponent(rel).standardizedFileURL
            guard file.path.hasPrefix(base.path + "/") else { return nil }
            return (file, FileKinds.contentType(forExtension: file.pathExtension))
        }
        if first == "file", parts.count >= 3, let file = try? library.fileURL(parts[1], parts.dropFirst(2).joined(separator: "/")) {
            return (file, FileKinds.contentType(forExtension: file.pathExtension))
        }
        return nil
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        if let url = task.request.url, url.path.hasPrefix("/preview/") { return preview(task, url) }
        guard let url = task.request.url, let (file, type) = SchemeHandler.resolve(url, library: library),
              let handle = try? FileHandle(forReadingFrom: file) else {
            task.didReceive(HTTPURLResponse(url: task.request.url!, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: [:])!)
            task.didReceive(Data()); task.didFinish(); return
        }
        defer { try? handle.close() }
        let size = Int((try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)??.intValue ?? 0)
        var headers = ["Content-Type": type, "Accept-Ranges": "bytes", "Cache-Control": "no-store"]
        // Saved HTML is shown as a page with no scripts and no network.
        if type == "text/html" && url.path.hasPrefix("/file/") {
            headers["Content-Security-Policy"] = "default-src 'none'; img-src taste: data:; style-src 'unsafe-inline' taste:; font-src taste: data:; media-src taste:"
        }
        var status = 200
        var start = 0, end = max(0, size - 1)
        if let range = task.request.value(forHTTPHeaderField: "Range"), range.hasPrefix("bytes=") {
            let nums = range.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
            if let s = Int(nums.first ?? "") { start = s }
            if nums.count > 1, let e = Int(nums[1]) { end = min(e, size - 1) }
            status = 206
            headers["Content-Range"] = "bytes \(start)-\(end)/\(size)"
        }
        try? handle.seek(toOffset: UInt64(start))
        var data = size == 0 ? Data() : ((try? handle.read(upToCount: end - start + 1)) ?? Data())
        // A paused card asks for the page held at its first frame; the saved file is not changed.
        // The style goes last, since anything before a doctype would put the page in quirks mode.
        if type == "text/html" && url.path.hasPrefix("/file/") && url.query == "still" && status == 200 {
            data += Data(SchemeHandler.stillStyle.utf8)
        }
        headers["Content-Length"] = String(data.count)
        task.didReceive(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { stopped.insert(ObjectIdentifier(task)) }
}

final class DropWebView: WKWebView {
    var onDrop: ([URL]) -> Void = { _ in }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(sender).isEmpty ? super.draggingEntered(sender) : fileDrag(sender)
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(sender).isEmpty ? super.draggingUpdated(sender) : fileDrag(sender)
    }

    private func fileDrag(_ sender: NSDraggingInfo) -> NSDragOperation {
        let accepted = sender.draggingSourceOperationMask.contains(.copy) && fileURLs(sender).contains {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        showDrop(accepted)
        return accepted ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        showDrop(false)
        super.draggingExited(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        fileURLs(sender).isEmpty ? super.prepareForDragOperation(sender) : fileDrag(sender) == .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { showDrop(false) }
        if fileURLs(sender).isEmpty { return super.performDragOperation(sender) }
        guard fileDrag(sender) == .copy else { return false }
        onDrop(fileURLs(sender))
        return true
    }

    private var dropVisible = false
    private func showDrop(_ visible: Bool) {
        guard dropVisible != visible else { return }
        dropVisible = visible
        evaluateJavaScript("window.tasteDrag?.(\(visible))")
    }

    private func fileURLs(_ sender: NSDraggingInfo) -> [URL] {
        (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var web: DropWebView!
    var library: Library!
    var api: TasteAPI!
    var server: HTTPServer?
    var saves: BrowserSaves!
    let devMode = ProcessInfo.processInfo.environment["TASTE_DEV"] == "1"

    func applicationDidFinishLaunching(_ note: Notification) {
        library = Library(root: Library.defaultRoot())
        let vocabularyText = Resources.text("craft-vocabulary.md")
        let vocabulary = Vocabulary.parse(vocabularyText)
        let labeler = Labeler(library: library, vocabulary: vocabulary) { prompt, image in try await ClaudeRunner.run(prompt: prompt, imagePath: image) }
        let capturer = SiteCapturer(library: library, probeSource: Resources.text("probe.js"))
        api = TasteAPI(library: library, labeler: labeler, capturer: capturer, vocabulary: vocabulary)
        api.guide = Guide.parse(vocabularyText)
        saves = BrowserSaves(library: library, api: api, devMode: devMode)
        buildMenu()
        buildWindow()
        api.notify = { [weak self] event in
            guard let self, let data = try? JSONSerialization.data(withJSONObject: event), let s = String(data: data, encoding: .utf8) else { return }
            self.web.evaluateJavaScript("window.tasteEvent && window.tasteEvent(\(s))")
        }
        let s = HTTPServer(port: 47811) { [weak self] req in
            guard let self else { return .text("Closing", status: 500) }
            return await self.serve(req)
        }
        do { try s.start(); server = s } catch { NSLog("Taste could not listen for browser saves: \(error)") }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil); return true
    }

    func serve(_ req: HTTPRequest) async -> HTTPResponse {
        if devMode, req.method == "GET", req.path.hasPrefix("/ui/") || req.path.hasPrefix("/file/"),
           let url = URL(string: "taste://app" + req.path), let (file, type) = SchemeHandler.resolve(url, library: library), let data = try? Data(contentsOf: file) {
            return HTTPResponse(status: 200, headers: ["Content-Type": type], body: data)
        }
        if devMode, req.method == "POST", req.path.hasPrefix("/dev/") { return await dev(req) }
        return await saves.handle(req)
    }

    /// Check-run hooks, available only with TASTE_DEV=1: move the window's view and photograph the real interface.
    func dev(_ req: HTTPRequest) async -> HTTPResponse {
        let body = req.json()
        switch req.path {
        case "/dev/eval":
            let r: Any? = try? await web.evaluateJavaScript((body["js"] as? String) ?? "")
            return .json(["result": r.flatMap { $0 is NSNull ? nil : "\($0)" } ?? ""])
        case "/dev/clipboard":
            let board = api.checkPasteboard ?? NSPasteboard.withUniqueName()
            api.checkPasteboard = board
            board.clearContents()
            let item = NSPasteboardItem()
            for (type, value) in (body["representations"] as? [String: String] ?? [:]) {
                guard let bytes = Data(base64Encoded: value) else { return .json(["error": "Invalid clipboard data"], status: 400) }
                item.setData(bytes, forType: NSPasteboard.PasteboardType(type))
            }
            if !item.types.isEmpty { board.writeObjects([item]) }
            return .json(["ok": true])
        case "/dev/size":
            let w = (body["width"] as? Double) ?? 1280, h = (body["height"] as? Double) ?? 800
            window.setContentSize(NSSize(width: w, height: h))
            return .json(["ok": true])
        case "/dev/snapshot":
            try? await Task.sleep(nanoseconds: UInt64(((body["wait"] as? Double) ?? 0.6) * 1_000_000_000))
            let config = WKSnapshotConfiguration()
            config.afterScreenUpdates = true
            guard let out = body["out"] as? String, let img = try? await web.takeSnapshot(configuration: config),
                  let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil), let png = Imaging.encode(cg) else { return .json(["error": "snapshot failed"], status: 500) }
            try? png.write(to: URL(fileURLWithPath: out))
            return .json(["ok": true, "width": cg.width, "height": cg.height])
        default:
            return .text("Not found", status: 404)
        }
    }

    func buildWindow() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(library: library), forURLScheme: "taste")
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "taste")
        config.websiteDataStore = .nonPersistent()
        web = DropWebView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800), configuration: config)
        web.registerForDraggedTypes([.fileURL])
        web.navigationDelegate = self
        web.uiDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        web.onDrop = { [weak self] urls in
            guard let self else { return }
            let result = self.api.saveManual(urls.map { .file($0, from: "dropped file") })
            if let bytes = try? JSONSerialization.data(withJSONObject: ["type": "dropped", "result": result]) {
                self.js("window.tasteEvent?.(\(String(decoding: bytes, as: UTF8.self)))")
            }
        }
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Taste"
        // The Library has a light-only surface, including behind the native title.
        window.appearance = NSAppearance(named: .aqua)
        window.titlebarAppearsTransparent = true
        window.backgroundColor = NSColor(srgbRed: 1, green: 247.0 / 255, blue: 232.0 / 255, alpha: 1)
        window.minSize = NSSize(width: 550, height: 520)
        window.contentView = web
        window.center()
        if !devMode { window.setFrameAutosaveName("TasteMain") }
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        // Saved pages and HTML must never reach the network from the interface.
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "taste-offline", encodedContentRuleList: #"[{"trigger":{"url-filter":"^https?://"},"action":{"type":"block"}}]"#) { [weak self] list, _ in
            guard let self else { return }
            if let list { self.web.configuration.userContentController.add(list) }
            self.web.load(URLRequest(url: URL(string: "taste://app/ui/index.html")!))
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let method = body["method"] as? String else { replyHandler(nil, "Bad message"); return }
        let params = body["params"] as? [String: Any] ?? [:]
        Task { @MainActor in
            do { replyHandler(try await self.api.call(method, params), nil) }
            catch { replyHandler(nil, error.localizedDescription) }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if url?.scheme == "taste" || url?.scheme == "about" || url?.scheme == "data" { decisionHandler(.allow); return }
        if let u = url, action.navigationType == .linkActivated, ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = action.request.url, ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
        return nil
    }

    // MARK: Menus

    func js(_ s: String) { web.evaluateJavaScript(s) }
    @objc func newSave() { window.makeKeyAndOrderFront(nil); js("window.tasteMenu && window.tasteMenu('new')") }
    @objc func pasteReference(_ sender: Any?) {
        guard let key = NSApp.keyWindow else { return }
        guard key === window else {
            key.firstResponder?.tryToPerform(#selector(NSText.paste(_:)), with: sender)
            return
        }
        web.evaluateJavaScript("window.tasteIsEditing?.()") { [weak self] editing, error in
            guard let self, error == nil, NSApp.keyWindow === self.window else { return }
            if editing as? Bool == true {
                let responder = self.window.firstResponder as? NSView
                if let responder, responder.isDescendant(of: self.web) {
                    responder.tryToPerform(#selector(NSText.paste(_:)), with: nil)
                } else {
                    self.web.tryToPerform(#selector(NSText.paste(_:)), with: nil)
                }
            } else {
                self.js("window.tasteMenu?.('paste')")
            }
        }
    }
    @objc func find() { window.makeKeyAndOrderFront(nil); js("window.tasteMenu && window.tasteMenu('find')") }
    @objc func chooseFiles() { js("window.tasteMenu && window.tasteMenu('choose')") }
    @objc func exportLibrary() { js("window.tasteMenu && window.tasteMenu('export')") }
    @objc func restoreLibrary() { js("window.tasteMenu && window.tasteMenu('restore')") }
    @objc func showLibrary() { NSWorkspace.shared.activateFileViewerSelecting([library.referencesDir]) }
    @objc func showAddOn() { NSWorkspace.shared.activateFileViewerSelecting([Resources.root.appendingPathComponent("Save to Taste add-on")]) }
    @objc func settings() { js("window.tasteMenu && window.tasteMenu('settings')") }

    func buildMenu() {
        let main = NSMenu()
        func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            if let t = target { i.target = t }
            return i
        }
        let appMenu = NSMenu()
        appMenu.addItem(item("About Taste", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Settings…", #selector(settings), ",", target: self))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Hide Taste", #selector(NSApplication.hide(_:)), "h"))
        appMenu.addItem(item("Quit Taste", #selector(NSApplication.terminate(_:)), "q"))
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(item("Save a Reference by Name…", #selector(newSave), "n", target: self))
        fileMenu.addItem(item("Choose Files to Save…", #selector(chooseFiles), "o", target: self))
        fileMenu.addItem(.separator())
        fileMenu.addItem(item("Export Library…", #selector(exportLibrary), "", target: self))
        fileMenu.addItem(item("Restore from Export…", #selector(restoreLibrary), "", target: self))
        fileMenu.addItem(item("Show Library in Finder", #selector(showLibrary), "", target: self))
        fileMenu.addItem(item("Show Browser Add-on in Finder", #selector(showAddOn), "", target: self))
        fileMenu.addItem(.separator())
        fileMenu.addItem(item("Close Window", #selector(NSWindow.performClose(_:)), "w"))
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(item("Undo", Selector(("undo:")), "z"))
        editMenu.addItem(item("Redo", Selector(("redo:")), "z", [.command, .shift]))
        editMenu.addItem(.separator())
        editMenu.addItem(item("Cut", #selector(NSText.cut(_:)), "x"))
        editMenu.addItem(item("Copy", #selector(NSText.copy(_:)), "c"))
        editMenu.addItem(item("Paste", #selector(pasteReference(_:)), "v", target: self))
        editMenu.addItem(item("Select All", #selector(NSText.selectAll(_:)), "a"))
        editMenu.addItem(.separator())
        editMenu.addItem(item("Find in Library", #selector(find), "f", target: self))
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
        for (title, sub) in [("Taste", appMenu), ("File", fileMenu), ("Edit", editMenu), ("Window", windowMenu)] {
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            top.submenu = sub
            main.addItem(top)
        }
        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
}
