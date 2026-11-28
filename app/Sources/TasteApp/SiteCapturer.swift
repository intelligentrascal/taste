import AppKit
import WebKit
import TasteCore

/// Taste's own capture for a pasted link: it opens the page in a hidden 1280 × 800 web view, scrolls it so
/// lazy content loads, and keeps the first screen and the stitched whole page like the browser add-on does.
/// Waits for one page load. Each capture has its own, so captures running side by side never answer each other's loads.
@MainActor
private final class PageLoad: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Error>?

    func run(_ view: WKWebView, _ url: URL) async throws {
        view.navigationDelegate = self
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            continuation = c
            view.load(URLRequest(url: url, timeoutInterval: 30))
            // A page that never finishes (a stalled tracker, an endless request) still gets captured as it stands.
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                self?.finish(nil)
            }
        }
    }

    private func finish(_ error: Error?) {
        guard let c = continuation else { return }
        continuation = nil
        if let error { c.resume(throwing: error) } else { c.resume() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(nil) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
}

@MainActor
final class SiteCapturer {
    static let viewport = CGSize(width: 1280, height: 800)
    let library: Library
    let probeSource: String

    init(library: Library, probeSource: String) {
        self.library = library
        self.probeSource = probeSource
    }

    struct Result {
        var probe: [String: Any]?
        var visible: Bool
        var wholePage: Capture?
    }

    private func makeWebView() -> (WKWebView, NSWindow) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: CGRect(origin: .zero, size: SiteCapturer.viewport), configuration: config)
        // WebKit pauses painting and timers in windows it thinks are covered; this hidden window must keep both running.
        let occlusion = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        // A nil argument reaches the BOOL parameter as NO.
        if view.responds(to: occlusion) { view.perform(occlusion, with: nil) }
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        // The window sits off every screen; it exists only so WebKit lays out and paints the page.
        let w = NSWindow(contentRect: CGRect(x: -30000, y: -30000, width: SiteCapturer.viewport.width, height: SiteCapturer.viewport.height),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = view
        w.orderFrontRegardless()
        return (view, w)
    }

    private func eval(_ view: WKWebView, _ js: String) async -> Any? {
        try? await view.callAsyncJavaScript(probeSource + "\n" + js, arguments: [:], in: nil, contentWorld: .defaultClient)
    }

    private func snapshot(_ view: WKWebView) async -> Data? {
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(origin: .zero, size: SiteCapturer.viewport)
        config.afterScreenUpdates = true
        guard let image = try? await view.takeSnapshot(configuration: config),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return Imaging.encode(cg)
    }

    func capture(url: URL, into id: String, session: String, wantWholePage: Bool = true) async -> Result {
        let (view, window) = makeWebView()
        let loader = PageLoad()
        defer { window.orderOut(nil); window.contentView = nil; withExtendedLifetime(loader) {} }
        do {
            try await loader.run(view, url)
        } catch {
            _ = try? library.addCapture(to: id, kind: .visible, data: nil, ext: "png", via: "taste", session: session, width: nil, height: nil,
                                    state: .failed, detail: "The page did not load: \(error.localizedDescription). The link is kept.")
            return Result(probe: nil, visible: false, wholePage: nil)
        }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        let probe = await eval(view, "return tasteProbe();") as? [String: Any]
        var visible = false
        if let first = await snapshot(view), let size = Imaging.size(of: first) {
            _ = try? library.addCapture(to: id, kind: .visible, data: first, ext: "png", via: "taste", session: session, width: size.0, height: size.1, state: .complete, detail: nil)
            visible = true
        }
        guard wantWholePage else { return Result(probe: probe, visible: visible, wholePage: nil) }
        var slices: [Capturing.SliceInput] = []
        var pageHeight = (probe?["pageHeight"] as? Int) ?? Int(SiteCapturer.viewport.height)
        var y = 0, screens = 0, failed = 0
        // A page that keeps growing or stalls is cut off here and marked incomplete by the verdict.
        let deadline = Date().addingTimeInterval(90)
        while y < min(pageHeight, maxWholePageHeight) && screens < 24 && Date() < deadline {
            let at = await eval(view, "return await tasteScrollTo(\(y));") as? [String: Any]
            if screens == 1 { _ = await eval(view, "return tasteHideFixed();") }
            let actual = (at?["y"] as? Int) ?? y
            pageHeight = max(pageHeight, (at?["pageHeight"] as? Int) ?? 0)
            try? await Task.sleep(nanoseconds: 250_000_000)
            if let shot = await snapshot(view) { slices.append(.init(data: shot, y: actual)) } else { failed += 1 }
            screens += 1
            if actual + Int(SiteCapturer.viewport.height) >= pageHeight { break }
            y = actual + Int(SiteCapturer.viewport.height)
        }
        let whole = try? Capturing.storeWholePage(library: library, id: id, session: session, via: "taste", cssWidth: Int(SiteCapturer.viewport.width),
                                                  pageHeight: pageHeight, slices: slices, failedSlices: failed)
        return Result(probe: probe, visible: visible, wholePage: whole)
    }
}
