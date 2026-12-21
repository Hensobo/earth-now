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
//  - It runs sandboxed with a home folder of its own and cannot ask for the app's preferences, but it may
//    read files. So the settings, the renderer and the Ultra detail pack are read from where the app keeps them.
import AppKit
import os
import ScreenSaver
import WebKit

/// Serves the renderer's files as earth://app/… (file:// does not allow ES modules), the way the app does:
/// its web folder, the Ultra detail pack under /ultra/ and today's images of the Sun under /remote/sdo/.
final class SaverSchemeHandler: NSObject, WKURLSchemeHandler {
    let root: URL
    /// The folder of the Ultra detail pack the app downloaded, if there is one
    let ultra: URL?
    init(root: URL, ultra: URL?) { self.root = root; self.ultra = ultra }

    private static let mime = ["html": "text/html", "js": "text/javascript", "json": "application/json", "jpg": "image/jpeg",
                               "jpeg": "image/jpeg", "png": "image/png", "webp": "image/webp", "glb": "model/gltf-binary",
                               "bin": "application/octet-stream", "txt": "text/plain", "tle": "text/plain"]
    /// Same two files as the app (NASA's server does not allow browser requests from other sites).
    private static let sdoFiles: Set<String> = ["latest_2048_0304.jpg", "latest_1024_HMIIC.jpg"]
    private var stopped = Set<ObjectIdentifier>()

    private func respond(_ task: WKURLSchemeTask, _ url: URL, _ data: Data, type: String) {
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                        headerFields: ["Content-Type": type, "Access-Control-Allow-Origin": "*"])!)
        task.didReceive(data)
        task.didFinish()
    }

    private func serve(_ task: WKURLSchemeTask, _ url: URL, base: URL, path: String) {
        let file = base.appendingPathComponent(path).standardizedFileURL
        guard file.path.hasPrefix(base.standardizedFileURL.path), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        respond(task, url, data, type: Self.mime[file.pathExtension.lowercased()] ?? "application/octet-stream")
    }

    private func remote(_ task: WKURLSchemeTask, _ url: URL) {
        let name = url.lastPathComponent
        guard Self.sdoFiles.contains(name), let source = URL(string: "https://sdo.gsfc.nasa.gov/assets/img/latest/\(name)") else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let id = ObjectIdentifier(task)
        URLSession.shared.dataTask(with: source) { [weak self] data, response, _ in
            DispatchQueue.main.async {
                guard let self, !self.stopped.contains(id) else { return }
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    task.didFailWithError(URLError(.badServerResponse)); return
                }
                self.respond(task, url, data, type: "image/jpeg")
            }
        }.resume()
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        if url.path.hasPrefix("/remote/sdo/") { return remote(task, url) }
        if url.path.hasPrefix("/ultra/") {
            guard let ultra else { task.didFailWithError(URLError(.fileDoesNotExist)); return }
            return serve(task, url, base: ultra, path: String(url.path.dropFirst("/ultra/".count)))
        }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        serve(task, url, base: root, path: String(path.dropFirst()))
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { stopped.insert(ObjectIdentifier(task)) }
}

/// One line in the system log (Console, or `log show --predicate 'eventMessage CONTAINS "EarthNowSaver"'`), to see what the host does.
/// (Not NSLog: the system log blanks its text out as private.)
let saverLogger = Logger(subsystem: "io.github.hensobo.earthnow.saver", category: "saver")
func saverLog(_ text: String) { saverLogger.log("EarthNowSaver: \(text, privacy: .public)") }

@objc(EarthNowSaverView)
final class EarthNowSaverView: ScreenSaverView, WKNavigationDelegate {
    private var web: WKWebView?
    private var quit: DispatchWorkItem?
    private let bundle = Bundle(for: EarthNowSaverView.self)

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1   // the page animates itself; this timer does nothing
        saverLog("init \(Int(frame.width))x\(Int(frame.height)) preview=\(isPreview)")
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
        saverLog("startAnimation preview=\(isPreview) hasPage=\(web != nil)")
        quit?.cancel()
        if web == nil { load() }
    }

    override func stopAnimation() {
        super.stopAnimation()
        saverLog("stopAnimation")
        tearDown()
    }

    /// The real home folder. The host's own "home" is its sandbox container.
    private var realHome: URL? {
        guard let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: dir))
    }
    /// The app's preferences file, read as a file (the sandbox does not let this host ask for them the usual way).
    private var appPreferences: NSDictionary? {
        guard let home = realHome else { return nil }
        return NSDictionary(contentsOf: home.appendingPathComponent("Library/Preferences/io.github.hensobo.earthnow.plist"))
    }

    /// The folder with the renderer. The screen saver inside the app carries none of its own (the Earth
    /// textures would be in the download twice), it uses the app's: first where the app last ran from
    /// (the app notes that in its preferences), then where macOS knows the app, then the usual places.
    /// A screen saver built on its own (./build-saver.sh) has the folder inside.
    private var webRoot: URL? {
        func web(in app: URL?) -> URL? {
            guard let dir = app?.appendingPathComponent("Contents/Resources/web"),
                  FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.html").path) else { return nil }
            return dir
        }
        if let own = bundle.resourceURL?.appendingPathComponent("web"),
           FileManager.default.fileExists(atPath: own.appendingPathComponent("index.html").path) { saverLog("renderer: own"); return own }
        var apps: [URL?] = [(appPreferences?["appPath"] as? String).map { URL(fileURLWithPath: $0) },
                            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "io.github.hensobo.earthnow"),
                            URL(fileURLWithPath: "/Applications/EarthNow.app")]
        if let home = realHome { apps.append(home.appendingPathComponent("Applications/EarthNow.app")) }
        for (i, app) in apps.enumerated() {
            if let dir = web(in: app) { saverLog("renderer: from the app (\(i))"); return dir }
        }
        saverLog("renderer: not found, the app is missing")
        return nil
    }

    /// The Ultra detail pack, if the app has downloaded it: ~/Library/Application Support/Earth Now/ultra-<n>
    /// with a manifest.json inside. The newest one counts.
    private var ultraPack: URL? {
        guard let dir = realHome?.appendingPathComponent("Library/Application Support/Earth Now") else { return nil }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let packs = names.compactMap { n -> (Int, URL)? in
            guard n.hasPrefix("ultra-"), let v = Int(n.dropFirst("ultra-".count)) else { return nil }
            let u = dir.appendingPathComponent(n, isDirectory: true)
            return FileManager.default.fileExists(atPath: u.appendingPathComponent("manifest.json").path) ? (v, u) : nil
        }
        return packs.max { $0.0 < $1.0 }?.1
    }

    /// The settings the wallpaper uses, so the screen saver shows the same view. The screen saver host runs in a
    /// sandbox with its own home folder and cannot ask for another app's preferences, but it may read files.
    /// So this reads the app's preferences file from the real home folder. Fallback: a file named
    /// "Earth Now.json" next to the .saver. Without either, the renderer's defaults.
    /// The settings hold the user's places, so nothing of their content goes to the log.
    private var configJSON: String {
        func valid(_ data: Data?) -> String? {
            guard let data, (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
            return String(data: data, encoding: .utf8)
        }
        if let s = valid(appPreferences?["config"] as? Data) {
            saverLog("settings read from the app's preferences"); return s
        }
        let file = bundle.bundleURL.deletingLastPathComponent().appendingPathComponent("Earth Now.json")
        if let s = valid(try? Data(contentsOf: file)) { saverLog("settings file read"); return s }
        saverLog("no settings readable, using defaults")
        return "{}"
    }

    private func load() {
        guard let root = webRoot else { return }
        let conf = WKWebViewConfiguration()
        let ultra = ultraPack
        saverLog("ultra pack: \(ultra == nil ? "none" : "found")")
        conf.setURLSchemeHandler(SaverSchemeHandler(root: root, ultra: ultra), forURLScheme: "earth")
        conf.websiteDataStore = .nonPersistent()
        // The host counts as hidden; the renderer must not wait for a visible page. No info line on a screen saver.
        conf.userContentController.addUserScript(WKUserScript(source: """
            Object.defineProperty(Document.prototype, 'hidden', { get: () => false });
            Object.defineProperty(Document.prototype, 'visibilityState', { get: () => 'visible' });
            window.__initialConfig = Object.assign(\(configJSON), { hud: false, ultraBase: "\(ultra == nil ? "" : "ultra/")" });
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: bounds, configuration: conf)
        w.autoresizingMask = [.width, .height]
        w.setValue(false, forKey: "drawsBackground")
        // WebKit pauses pages in windows it believes are covered, and this host's window always counts as covered.
        let sel = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        saverLog("occlusion switch available=\(w.responds(to: sel))")
        w.navigationDelegate = self
        if w.responds(to: sel) {
            typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(w.method(for: sel), to: Setter.self)(w, sel, false)
        }
        addSubview(w)
        w.load(URLRequest(url: URL(string: "earth://app/index.html")!))
        web = w
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        saverLog("page loaded")
        // After 10 s: is the page still drawing? (The known fault is a picture that stops after a few seconds.)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak webView] in
            let js = "let n = 0; const t0 = performance.now();"
                + "await new Promise(r => { const f = () => { n++; if (performance.now() - t0 < 2000) requestAnimationFrame(f); else r(); }; requestAnimationFrame(f); setTimeout(r, 2500); });"
                + "return n + ' frames in 2 s, online=' + navigator.onLine;"
            webView?.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { res in
                if case .success(let v) = res { saverLog("after 10 s: \(v)") } else { saverLog("after 10 s: no answer from the page") }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { saverLog("page failed: \(error.localizedDescription)") }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { saverLog("page failed early: \(error.localizedDescription)") }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { saverLog("web process ended") }

    private func tearDown() {
        web?.stopLoading()
        web?.removeFromSuperview()
        web = nil
    }

    /// The screen saver ends. Stop rendering; and because the host keeps finished instances for good, let it go
    /// shortly afterwards (not at once: leaving immediately can take the system's screen saver engine down with it).
    /// A new start within that time cancels it. The preview in System Settings is left alone.
    @objc private func willStop() {
        saverLog("willstop preview=\(isPreview)")
        tearDown()
        guard !isPreview else { return }
        let work = DispatchWorkItem { exit(0) }
        quit = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}
