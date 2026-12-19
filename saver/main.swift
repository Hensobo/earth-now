// Earth Now as a macOS screen saver (.saver): the same renderer as the wallpaper (web/index.html),
// shown by the system's screen saver host. Built by build-saver.sh.
//
// PROTOTYPE (issue 4). What is known about the host, legacyScreenSaver, and why the code looks as it does:
//  - It reports its window as occluded, and WebKit stops drawing occluded pages: the picture goes blank
//    after a few seconds. Two measures: turn off WebKit's occlusion check (private call, skipped when it
//    is missing), and tell the page it is visible.
//  - Since macOS 14 it does not reliably call stopAnimation when the screen saver ends, and it keeps old
//    instances alive. The distributed notification com.apple.screensaver.willstop tells when it ends;
//    then the page is torn down so nothing keeps rendering behind the desktop.
//  - It runs sandboxed: it cannot read the app's settings. For now the view comes from a file next to the
//    bundle if the sandbox lets it be read, otherwise from the built-in defaults.
import AppKit
import ScreenSaver
import WebKit

/// Serves the renderer's files from the bundle as earth://app/… (file:// does not allow ES modules).
final class SaverSchemeHandler: NSObject, WKURLSchemeHandler {
    let root: URL
    init(root: URL) { self.root = root }

    private static let mime = ["html": "text/html", "js": "text/javascript", "json": "application/json", "jpg": "image/jpeg",
                               "jpeg": "image/jpeg", "png": "image/png", "webp": "image/webp", "glb": "model/gltf-binary",
                               "bin": "application/octet-stream", "txt": "text/plain", "tle": "text/plain"]

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        let file = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        guard file.path.hasPrefix(root.standardizedFileURL.path), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let type = Self.mime[file.pathExtension.lowercased()] ?? "application/octet-stream"
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                        headerFields: ["Content-Type": type, "Access-Control-Allow-Origin": "*"])!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

@objc(EarthNowSaverView)
final class EarthNowSaverView: ScreenSaverView {
    private var web: WKWebView?
    private var quit: DispatchWorkItem?
    private let bundle = Bundle(for: EarthNowSaverView.self)

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1   // the page animates itself; this timer does nothing
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(willStop),
                                                            name: Notification.Name("com.apple.screensaver.willstop"), object: nil)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    override var hasConfigureSheet: Bool { false }
    override var configureSheet: NSWindow? { nil }

    override func draw(_ rect: NSRect) {
        NSColor.black.setFill()
        rect.fill()
    }

    override func startAnimation() {
        super.startAnimation()
        quit?.cancel()
        if web == nil { load() }
    }

    override func stopAnimation() {
        super.stopAnimation()
        tearDown()
    }

    /// The settings the wallpaper uses, if the app has put them where the sandbox lets this bundle read: a file
    /// named "Earth Now.json" next to the .saver. (Whether the sandbox allows that is still to be tested.)
    private var configJSON: String {
        let file = bundle.bundleURL.deletingLastPathComponent().appendingPathComponent("Earth Now.json")
        if let data = try? Data(contentsOf: file), (try? JSONSerialization.jsonObject(with: data)) != nil,
           let s = String(data: data, encoding: .utf8) { return s }
        return "{}"
    }

    private func load() {
        guard let root = bundle.resourceURL?.appendingPathComponent("web") else { return }
        let conf = WKWebViewConfiguration()
        conf.setURLSchemeHandler(SaverSchemeHandler(root: root), forURLScheme: "earth")
        conf.websiteDataStore = .nonPersistent()
        // The host counts as hidden; the renderer must not wait for a visible page. No info line on a screen saver.
        conf.userContentController.addUserScript(WKUserScript(source: """
            Object.defineProperty(Document.prototype, 'hidden', { get: () => false });
            Object.defineProperty(Document.prototype, 'visibilityState', { get: () => 'visible' });
            window.__initialConfig = Object.assign(\(configJSON), { hud: false });
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: bounds, configuration: conf)
        w.autoresizingMask = [.width, .height]
        w.setValue(false, forKey: "drawsBackground")
        // WebKit pauses pages in windows it believes are covered, and this host's window always counts as covered.
        let sel = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        if w.responds(to: sel) {
            typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(w.method(for: sel), to: Setter.self)(w, sel, false)
        }
        addSubview(w)
        w.load(URLRequest(url: URL(string: "earth://app/index.html")!))
        web = w
    }

    private func tearDown() {
        web?.stopLoading()
        web?.removeFromSuperview()
        web = nil
    }

    /// The screen saver ends. Stop rendering; and because the host keeps finished instances for good, let it go
    /// shortly afterwards (not at once: leaving immediately can take the system's screen saver engine down with it).
    /// A new start within that time cancels it. The preview in System Settings is left alone.
    @objc private func willStop() {
        tearDown()
        guard !isPreview else { return }
        let work = DispatchWorkItem { exit(0) }
        quit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}
