// Earth Now (Live Earth Wallpaper) – shows web/index.html as an animated desktop background.
// One borderless window per screen at desktop level (below the desktop icons),
// click-through, on all Spaces. Controlled from the menu bar icon and a settings
// window with a live preview.
//
// UI strings are English; translations live in app/Localization/<lang>.lproj.

import AppKit
import Combine
import CryptoKit
import MapKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Localized UI string (English source, see app/Localization).
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }
/// The installed version, as in Info.plist (written by build.sh from the VERSION file)
let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

/// The Moon, the Sun and the planets. Version 1.1 was Earth only and had this off;
/// version 2.0 turns it on. build.sh leaves their textures out of the app while it is off.
let showsPlanets = true

// MARK: - Configuration (passed to the web page 1:1 as JSON)

enum Motion: String, Codable, CaseIterable, Identifiable {
    case orbit, fixed, sun
    case fromEarth = "earth"
    case issChase = "iss-chase", issAbove = "iss-above"
    case earthMoon = "earth-moon"
    var isISS: Bool { self == .issChase || self == .issAbove }
    /// Camera placed by the view itself (ISS views, Earth & Moon), not by zoom & co.
    var isSpecialView: Bool { isISS || self == .earthMoon }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .orbit: return L("Orbit")
        case .fixed: return L("Stay Above Place")
        case .sun: return L("Follow the Sun")
        case .fromEarth: return L("As Seen from Earth")
        case .issChase: return L("ISS Chase")
        case .issAbove: return L("Above the ISS")
        case .earthMoon: return L("Earth & Moon")
        }
    }
    /// Icon in the menu bar menu
    var symbol: String {
        switch self {
        case .orbit: return "arrow.triangle.2.circlepath"
        case .fixed: return "mappin"
        case .sun: return "sun.max.fill"
        case .fromEarth: return "eye"
        case .issChase: return "airplane"
        case .issAbove: return "scope"
        case .earthMoon: return "moon.stars"
        }
    }
    func help(for body: Planet) -> String {
        if self == .issChase { return L("The camera flies right behind the space station along its real orbit, the horizon ahead.") }
        if self == .issAbove { return L("The camera floats high above the space station and follows it around the Earth. The station is shown enlarged.") }
        if self == .earthMoon { return L("Earth and Moon side by side from far away – real sizes, real distance, real phase.") }
        if body == .earth {
            switch self {
            case .orbit: return L("The camera slowly circles the Earth – day and night stay true to the real time.")
            case .fixed: return L("The camera stays above your place – watch day turn into night there, live.")
            default: return L("The line between day and night stays in view while the Earth turns beneath it in real time.")
            }
        }
        switch self {
        case .orbit: return L("The camera slowly circles it – day and night are exactly where they are right now.")
        case .fixed: return L("The camera stays above the chosen place – watch the sun move across its sky.")
        case .sun: return L("The line between day and night stays in view while it turns beneath it in real time.")
        case .fromEarth: return L("Shows it exactly as it looks from Earth right now – with its real phase.")
        case .issChase, .issAbove, .earthMoon: return ""
        }
    }
    /// "As seen from Earth" makes no sense for the Earth itself.
    static func options(for body: Planet) -> [Motion] {
        switch body {
        case .earth: return [.orbit, .fixed, .sun]
        case .sun: return []
        default: return [.orbit, .fixed, .sun, .fromEarth]
        }
    }
}

/// The planet (or Moon, or Pluto) on the desktop. Raw values match the web page's `body` parameter.
enum Planet: String, Codable, CaseIterable, Identifiable {
    case sun, mercury, venus, earth, moon, mars, jupiter, saturn, uranus, neptune, pluto
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sun: return L("Sun")
        case .mercury: return L("Mercury")
        case .venus: return L("Venus")
        case .earth: return L("Earth")
        case .moon: return L("Moon")
        case .mars: return L("Mars")
        case .jupiter: return L("Jupiter")
        case .saturn: return L("Saturn")
        case .uranus: return L("Uranus")
        case .neptune: return L("Neptune")
        case .pluto: return L("Pluto")
        }
    }
    /// What kind of body this is, shown above the row of bodies. The Sun is a star, the Moon is no planet,
    /// and Pluto has been a dwarf planet since the IAU's vote in 2006.
    var heading: String {
        switch self {
        case .sun: return L("Star")
        case .moon: return L("Celestial Body")
        case .pluto: return L("Dwarf Planet")
        default: return L("Planet")
        }
    }
    /// Thumbnail rendered from the app's own renderer (web/thumbs)
    var thumbnail: NSImage? {
        Bundle.main.resourceURL.flatMap { NSImage(contentsOf: $0.appendingPathComponent("web/thumbs/\(rawValue).jpg")) }
    }
    /// Places to fly to (planetocentric latitude/longitude, east-positive). The first one is the default.
    var places: [Place] {
        switch self {
        case .earth: return Place.quick
        case .sun: return [.init(name: L("Sun"), lat: 0, lon: 0)]
        case .moon: return [.init(name: L("Near Side"), lat: 0, lon: 0), .init(name: L("Apollo 11"), lat: 0.67, lon: 23.47),
                            .init(name: L("Tycho"), lat: -43.3, lon: -11.2), .init(name: L("Mare Imbrium"), lat: 32.8, lon: -15.6),
                            .init(name: L("Far Side"), lat: 0, lon: 180), .init(name: L("South Pole"), lat: -85, lon: 0)]
        case .mercury: return [.init(name: L("Equator"), lat: 0, lon: 0), .init(name: L("Caloris Basin"), lat: 30.5, lon: -170.2),
                               .init(name: L("North Pole"), lat: 80, lon: 0)]
        case .venus: return [.init(name: L("Equator"), lat: 0, lon: 0), .init(name: L("North Pole"), lat: 75, lon: 0),
                             .init(name: L("South Pole"), lat: -75, lon: 0)]
        case .mars: return [.init(name: L("Valles Marineris"), lat: -13.9, lon: -59.2), .init(name: L("Olympus Mons"), lat: 18.65, lon: -133.8),
                            .init(name: L("Jezero Crater"), lat: 18.4, lon: 77.5), .init(name: L("Gale Crater"), lat: -5.4, lon: 137.8),
                            .init(name: L("North Pole"), lat: 85, lon: 0)]
        case .jupiter: return [.init(name: L("Great Red Spot"), lat: -20, lon: -47), .init(name: L("Equator"), lat: 0, lon: 0),
                               .init(name: L("North Pole"), lat: 75, lon: 0)]
        case .saturn: return [.init(name: L("Ring View"), lat: -25, lon: 0), .init(name: L("Equator"), lat: 0, lon: 0),
                              .init(name: L("North Pole"), lat: 78, lon: 0)]
        case .uranus: return [.init(name: L("North Pole"), lat: 75, lon: 0), .init(name: L("Equator"), lat: 0, lon: 0)]
        case .neptune: return [.init(name: L("Equator"), lat: 0, lon: 0), .init(name: L("South Pole"), lat: -75, lon: 0)]
        // New Horizons saw one side up close (2015); the side that faces Charon (longitude 0) only from far away.
        case .pluto: return [.init(name: L("Sputnik Planitia"), lat: 20, lon: 180), .init(name: L("North Pole"), lat: 75, lon: 180),
                             .init(name: L("Charon Side"), lat: 0, lon: 0)]
        }
    }
}

/// Texture detail for Earth: high = 8K night lights and clouds (sharper, more graphics memory)
enum TextureDetail: String, Codable, CaseIterable, Identifiable {
    case standard, high, ultra
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return L("Standard")
        case .high: return L("High")
        case .ultra: return L("Ultra")
        }
    }
}

/// Ultra texture detail: NASA's full-resolution maps as 10°×10° tiles, downloaded once on request
/// (GitHub release "textures-ultra-<n>", built by .github/workflows/ultra-pack.yml), checked against
/// its SHA-256 and unpacked to ~/Library/Application Support/Earth Now/ultra-<n>. The renderer loads
/// the tiles around the view through earth://app/ultra/….
final class UltraPack: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = UltraPack()
    static let version = 1
    static let zipURL = URL(string: "https://github.com/Hensobo/earth-now/releases/download/textures-ultra-\(version)/earth-now-ultra-\(version).zip")!
    static let shaURL = URL(string: zipURL.absoluteString + ".sha256")!
    static let approxSize = "33 MB"

    enum State: Equatable { case notInstalled, downloading(Double), installing, installed(Int64), failed(String) }
    @Published private(set) var state: State = .notInstalled
    let directory: URL
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var expectedSHA: String?

    override init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = support.appendingPathComponent("Earth Now/ultra-\(Self.version)", isDirectory: true)
        super.init()
        refresh()
    }

    var isInstalled: Bool { FileManager.default.fileExists(atPath: directory.appendingPathComponent("manifest.json").path) }
    /// Path for the renderer ("" = not installed)
    var rendererBase: String { isInstalled ? "ultra/" : "" }

    private func refresh() {
        state = isInstalled ? .installed(Self.folderSize(directory)) : .notInstalled
        EarthViews.shared.eval("window.applyConfig && applyConfig({ultraBase: \"\(rendererBase)\"})")
    }

    func download() {
        state = .downloading(0)
        // First the small checksum file, then the pack with progress
        URLSession.shared.dataTask(with: Self.shaURL) { data, response, _ in
            DispatchQueue.main.async {
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200,
                      let sha = String(data: data, encoding: .utf8)?.split(separator: " ").first.map({ String($0).lowercased() }),
                      sha.count == 64 else {
                    self.state = .failed(L("The detail pack is not available right now. Please try again later.")); return
                }
                self.expectedSHA = sha
                let session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
                self.session = session
                self.task = session.downloadTask(with: Self.zipURL)
                self.task?.resume()
            }
        }.resume()
    }

    func cancel() { task?.cancel(); task = nil; refresh() }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
        refresh()
    }

    /// For testing or offline installs: a pack downloaded by hand (e.g. from a CI run)
    func installFromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.message = L("Choose an Earth Now detail pack (.zip)")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        install(zip: url, expectedSHA: nil, deleteAfter: false)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                    totalBytesWritten written: Int64, totalBytesExpectedToWrite total: Int64) {
        if total > 0 { state = .downloading(Double(written) / Double(total)) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200 else {
            state = .failed(L("The detail pack is not available right now. Please try again later.")); return
        }
        // The file at `location` is deleted when this method returns: move it first
        let zip = FileManager.default.temporaryDirectory.appendingPathComponent("earth-now-ultra-\(Self.version).zip")
        try? FileManager.default.removeItem(at: zip)
        do { try FileManager.default.moveItem(at: location, to: zip) } catch {
            state = .failed(L("The detail pack could not be saved.")); return
        }
        install(zip: zip, expectedSHA: expectedSHA, deleteAfter: true)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()
        if let error = error as NSError?, error.code != NSURLErrorCancelled {
            state = .failed(L("The download was interrupted. Please check your connection and try again."))
        }
    }

    private func install(zip: URL, expectedSHA: String?, deleteAfter: Bool) {
        state = .installing
        let directory = self.directory
        DispatchQueue.global(qos: .userInitiated).async {
            let error: String? = {
                defer { if deleteAfter { try? FileManager.default.removeItem(at: zip) } }
                if let expectedSHA, Self.sha256(of: zip) != expectedSHA { return L("The download is damaged. Please try again.") }
                let fm = FileManager.default
                let staging = directory.deletingLastPathComponent().appendingPathComponent("ultra-staging", isDirectory: true)
                try? fm.removeItem(at: staging)
                try? fm.createDirectory(at: staging.deletingLastPathComponent(), withIntermediateDirectories: true)
                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", zip.path, staging.path]
                do { try unzip.run() } catch { return L("The detail pack is not valid.") }
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0,
                      fm.fileExists(atPath: staging.appendingPathComponent("manifest.json").path),
                      fm.fileExists(atPath: staging.appendingPathComponent("day/0_0.jpg").path) else {
                    try? fm.removeItem(at: staging)
                    return L("The detail pack is not valid.")
                }
                try? fm.removeItem(at: directory)
                do { try fm.moveItem(at: staging, to: directory) } catch { return L("The detail pack could not be saved.") }
                return nil
            }()
            DispatchQueue.main.async {
                if let error { self.state = .failed(error) } else { self.refresh() }
            }
        }
    }

    private static func sha256(of url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try? h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func folderSize(_ url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.fileSizeKey]
        let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys)?.allObjects as? [URL] ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: Set(keys)).fileSize) ?? 0) }
    }
}

/// Settings row for the Ultra detail pack: download with progress, or installed with size and Remove
struct UltraPackRow: View {
    @ObservedObject private var pack = UltraPack.shared
    var body: some View {
        switch pack.state {
        case .notInstalled:
            VStack(alignment: .leading, spacing: 6) {
                Text(String(format: L("Ultra shows NASA's maps in full resolution around the place you look at. It needs a detail pack (about %@, downloaded once from GitHub)."), UltraPack.approxSize))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(L("Download Detail Pack")) { pack.download() }
                    Button(L("Choose File…")) { pack.installFromFile() }.buttonStyle(.link)
                }
            }
        case .downloading(let f):
            HStack(spacing: 10) {
                ProgressView(value: f)
                Text("\(Int(f * 100)) %").monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                Button(L("Cancel")) { pack.cancel() }
            }
        case .installing:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Installing detail pack…")).foregroundStyle(.secondary) }
        case .installed(let bytes):
            HStack {
                Label(L("Detail pack installed"), systemImage: "checkmark.circle.fill")
                Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)).foregroundStyle(.secondary)
                Spacer()
                Button(L("Remove")) { pack.remove() }
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(L("Try Again")) { pack.download() }
                    Button(L("Choose File…")) { pack.installFromFile() }.buttonStyle(.link)
                }
            }
        }
    }
}

enum CloudMode: String, Codable, CaseIterable, Identifiable {
    case live, `static`, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .live: return L("Live")
        case .static: return L("Static")
        case .off: return L("Off")
        }
    }
}

struct EarthConfig: Codable, Equatable {
    /// nil in settings saved by version 1 – that was always the Earth
    var body: Planet? = .earth
    var motion: Motion = .orbit
    var speed: Double = 0.4
    var lat: Double = 51.0
    var lon: Double = 10.0
    var place: String = L("Germany")
    var zoom: Double = 0.62
    var pitch: Double = 0
    var heading: Double = 0
    var tilt: Double = 18
    var fov: Double = 30
    var x: Double = 0
    var y: Double = 0
    var fps: Int = 30
    var hud: Bool = false
    var clouds: CloudMode = .live
    /// Aurora and storm animations
    var fx: Bool = true
    /// Earth's auroras as 3D curtains (uses more GPU) instead of flat (default, saves power)
    var aurora3d: Bool = false
    /// Earth's clouds with height, lit and shaded sides (uses more GPU) instead of a flat layer (default)
    var clouds3d: Bool = false
    /// The Sun as a sphere with a flowing surface and prominences (uses more GPU) instead of the disc with the live image
    var sun3d: Bool = false
    var detail: TextureDetail = .standard
    /// International Space Station: marker and its orbit
    var iss: Bool = true
    var issPath: Bool = true
    /// Constellation figures with their names, and markers for deep-sky objects
    var skyLabels: Bool = false
    /// Pinned places on Earth: a dot with name and local time
    var pins: [Pin] = []
    var showPins: Bool = true

    var currentBody: Planet { body ?? .earth }

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = EarthConfig()
        func v<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? fallback }
        body = v(.body, Planet.earth); motion = v(.motion, d.motion); speed = v(.speed, d.speed)
        lat = v(.lat, d.lat); lon = v(.lon, d.lon); place = v(.place, d.place); zoom = v(.zoom, d.zoom)
        pitch = v(.pitch, d.pitch); heading = v(.heading, d.heading); tilt = v(.tilt, d.tilt); fov = v(.fov, d.fov)
        x = v(.x, d.x); y = v(.y, d.y); fps = v(.fps, d.fps); hud = v(.hud, d.hud); clouds = v(.clouds, d.clouds)
        fx = v(.fx, d.fx); aurora3d = v(.aurora3d, d.aurora3d); clouds3d = v(.clouds3d, d.clouds3d); sun3d = v(.sun3d, d.sun3d); detail = v(.detail, d.detail); iss = v(.iss, d.iss); issPath = v(.issPath, d.issPath); skyLabels = v(.skyLabels, d.skyLabels)
        pins = v(.pins, d.pins); showPins = v(.showPins, d.showPins)
    }

    var json: String {
        String(data: try! JSONEncoder().encode(self), encoding: .utf8)!
    }
}

/// A view = camera settings without place and motion.
struct ViewPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var symbol: String = "star"
    var zoom: Double, pitch: Double, heading: Double, tilt: Double, fov: Double, x: Double, y: Double
    var builtin = false
    /// Mirrorable: the Earth can sit on the left or right (optional so older saved views still decode)
    var mirrorable: Bool? = nil
    /// Views that follow the ISS (camera is placed by the ISS, not by zoom & co.)
    var motion: Motion? = nil
    var earthOnly: Bool { motion?.isSpecialView == true }

    static let builtins: [ViewPreset] = [
        .init(name: L("Whole Earth"), symbol: "globe.europe.africa", zoom: 0.62, pitch: 0, heading: 0, tilt: 18, fov: 30, x: 0, y: 0, builtin: true),
        .init(name: L("Close-up"), symbol: "circle.bottomhalf.filled", zoom: 2.2, pitch: 20, heading: 0, tilt: 0, fov: 30, x: 0, y: -0.35, builtin: true),
        .init(name: L("Horizon"), symbol: "sun.horizon.fill", zoom: 4.2, pitch: 66, heading: 0, tilt: 0, fov: 50, x: 0, y: 0, builtin: true),
        .init(name: L("Side View"), symbol: "circle.righthalf.filled", zoom: 1.25, pitch: 0, heading: 0, tilt: 20, fov: 30, x: 0.55, y: 0, builtin: true, mirrorable: true),
        .init(name: L("Far Out"), symbol: "smallcircle.filled.circle", zoom: 0.3, pitch: 0, heading: 0, tilt: 18, fov: 30, x: 0, y: 0, builtin: true),
        .init(name: L("ISS Chase"), symbol: "airplane", zoom: 0.62, pitch: 0, heading: 0, tilt: 0, fov: 30, x: 0, y: 0, builtin: true, motion: .issChase),
        .init(name: L("Above the ISS"), symbol: "scope", zoom: 0.62, pitch: 0, heading: 0, tilt: 0, fov: 30, x: 0, y: 0, builtin: true, motion: .issAbove),
        .init(name: L("Earth & Moon"), symbol: "moon.stars", zoom: 0.62, pitch: 0, heading: 0, tilt: 0, fov: 30, x: 0, y: 0, builtin: true, motion: .earthMoon),
    ]

    /// Left variant: x and rotation mirrored.
    var mirrored: ViewPreset {
        var v = self; v.x = -x; v.tilt = -tilt; return v
    }

    func matches(_ c: EarthConfig) -> Bool {
        func eq(_ v: ViewPreset) -> Bool {
            abs(c.zoom - v.zoom) < 0.01 && abs(c.pitch - v.pitch) < 0.5 && abs(c.heading - v.heading) < 0.5 &&
                abs(c.tilt - v.tilt) < 0.5 && abs(c.fov - v.fov) < 0.5 && abs(c.x - v.x) < 0.01 && abs(c.y - v.y) < 0.01
        }
        if let m = motion { return c.motion == m }
        if c.motion.isSpecialView { return false }
        return eq(self) || (mirrorable == true && eq(mirrored))
    }

    func apply(to c: inout EarthConfig, left: Bool = false) {
        if let m = motion { c.motion = m; return }
        if c.motion.isSpecialView { c.motion = .orbit }
        let v = mirrorable == true && left ? mirrored : self
        c.zoom = v.zoom; c.pitch = v.pitch; c.heading = v.heading; c.tilt = v.tilt; c.fov = v.fov; c.x = v.x; c.y = v.y
    }
}

/// A pinned place: a dot on the globe with its name and its local time.
struct Pin: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var lat: Double
    var lon: Double
    /// IANA time zone such as "Asia/Tokyo". Unknown: the globe shows the name without a time.
    var tz: String?
    /// The place as it was found, shown next to a name of one's own ("Mum" · Sydney)
    var place: String?
    /// A small sign in front of the name, one of `Pin.icons`; nil = none
    var icon: String?

    /// The signs to choose from: the renderer's name, the matching SF Symbol for the settings, and the title
    static let icons: [(id: String, symbol: String, title: String)] = [
        ("heart", "heart.fill", L("Heart")), ("home", "house.fill", L("Home")), ("star", "star.fill", L("Star")),
        ("person", "person.fill", L("Person")), ("people", "person.2.fill", L("Family")), ("work", "briefcase.fill", L("Work")),
        ("plane", "airplane", L("Travel")), ("sun", "sun.max.fill", L("Holiday")),
    ]

    /// The local time as the settings and the globe write it: "9:44 AM", in German "9:44 Uhr".
    /// (web/index.html, pinTime, writes it the same way.)
    static func clock(_ date: Date, _ tz: TimeZone) -> String {
        let lang = Bundle.main.preferredLocalizations.first ?? "en"
        let f = DateFormatter()
        f.timeZone = tz
        if lang.hasPrefix("de") { f.locale = Locale(identifier: "de_DE"); f.dateFormat = "H:mm"; return f.string(from: date) + " Uhr" }
        if lang.hasPrefix("zh") { f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "HH:mm"; return f.string(from: date) }
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mm a"
        return f.string(from: date)
    }

    /// More than this and the globe turns into a list of labels
    static let limit = 8
}

struct Place: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var lat: Double
    var lon: Double
    /// Time zone, known for places found through the search
    var tz: String? = nil

    static let quick: [Place] = [
        .init(name: L("Germany"), lat: 51.0, lon: 10.0),
        .init(name: L("Europe"), lat: 48.0, lon: 12.0),
        .init(name: L("North America"), lat: 40.0, lon: -98.0),
        .init(name: L("South America"), lat: -15.0, lon: -60.0),
        .init(name: L("Africa"), lat: 5.0, lon: 20.0),
        .init(name: L("Asia"), lat: 30.0, lon: 95.0),
        .init(name: L("Australia"), lat: -25.0, lon: 134.0),
        .init(name: L("North Pole"), lat: 80.0, lon: 0.0),
    ]
}

// MARK: - Screen saver

/// The screen saver that comes inside the app ("Earth Now.saver" in Resources, built by build-saver.sh).
/// Installing copies it to ~/Library/Screen Savers, where macOS looks for screen savers of the user.
/// It has no renderer of its own: it uses the app's web folder and reads the app's settings, so it
/// shows the view of the wallpaper. Without the app it shows nothing.
final class ScreenSaverInstaller: ObservableObject {
    static let shared = ScreenSaverInstaller()
    @Published private(set) var installed = false
    @Published var failed = false

    private let fm = FileManager.default
    private var bundled: URL? {
        guard let u = Bundle.main.resourceURL?.appendingPathComponent("Earth Now.saver"), fm.fileExists(atPath: u.path) else { return nil }
        return u
    }
    private var folder: URL { fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Screen Savers") }
    private var target: URL { folder.appendingPathComponent("Earth Now.saver") }
    /// Builds without the screen saver inside show no row for it.
    var available: Bool { bundled != nil }

    private init() { installed = fm.fileExists(atPath: target.path) }

    private func copy() throws {
        guard let bundled else { throw CocoaError(.fileNoSuchFile) }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }   // our own bundle, replaced by the same from the app
        try fm.copyItem(at: bundled, to: target)
    }

    func install() {
        do { try copy(); failed = false; installed = true; showGuide() }
        catch { failed = true; installed = fm.fileExists(atPath: target.path) }
    }

    func remove() {
        try? fm.trashItem(at: target, resultingItemURL: nil)
        installed = fm.fileExists(atPath: target.path)
    }

    /// The screen saver lives in a pane of its own up to macOS 15 and inside Wallpaper since macOS 26.
    /// An address System Settings does not know lands on General, so pick the one this system has.
    private static let ownPane = "com.apple.ScreenSaver-Settings.extension"
    let hasOwnPane: Bool = {
        let dir = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.contains { Bundle(url: dir.appendingPathComponent($0))?.bundleIdentifier == ScreenSaverInstaller.ownPane }
    }()

    func openSystemSettings() {
        let address = hasOwnPane ? Self.ownPane : "com.apple.Wallpaper-Settings.extension?ScreenSaver"
        if let u = URL(string: "x-apple.systempreferences:" + address) { NSWorkspace.shared.open(u) }
    }

    /// Installing is not enough: macOS wants the screen saver chosen by hand, a few clicks deep in
    /// System Settings. The guide shows those clicks, opens System Settings and stays on top of it.
    private var guide: NSPanel?
    func showGuide() {
        guide?.close()
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 100),
                        styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.isMovableByWindowBackground = true
        p.isReleasedWhenClosed = false
        p.level = .floating
        p.hidesOnDeactivate = false
        let host = NSHostingView(rootView: ScreenSaverGuide(newPane: !hasOwnPane,
                                                            open: { [weak self] in self?.openSystemSettings() },
                                                            close: { [weak p] in p?.close() }))
        p.contentView = host
        p.setContentSize(host.fittingSize)
        if let v = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame {
            p.setFrameTopLeftPoint(NSPoint(x: v.maxX - p.frame.width - 24, y: v.maxY - 24))   // top right, beside System Settings
        }
        guide = p
        p.orderFrontRegardless()
    }

    /// At launch: tell the screen saver where the app is, and bring an installed screen saver up to date
    /// when the app has a newer one inside (after an update of the app).
    func appDidLaunch() {
        UserDefaults.standard.set(Bundle.main.bundlePath, forKey: "appPath")
        guard installed, let bundled else { return }
        let binary = "Contents/MacOS/EarthNowSaver"
        let new = try? Data(contentsOf: bundled.appendingPathComponent(binary))
        let old = try? Data(contentsOf: target.appendingPathComponent(binary))
        if new != nil, new != old { try? copy() }
    }
}

/// Settings row for the screen saver: install it, or installed with the way to System Settings and Remove
struct ScreenSaverRow: View {
    @ObservedObject private var saver = ScreenSaverInstaller.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SettingsBadge(symbol: "sparkles.tv", color: .purple)
                Text(L("Screen Saver"))
                Spacer()
                if saver.installed {
                    Button(L("Set Up…")) { saver.showGuide() }
                    Button(L("Remove")) { saver.remove() }
                } else {
                    Button(L("Install")) { saver.install() }
                }
            }
            Text(saver.failed ? L("The screen saver could not be installed.")
                 : saver.installed ? L("Installed. It shows the same view as your wallpaper once you have chosen it in System Settings.")
                 : L("Shows the same view as your wallpaper while the Mac is idle."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

final class GuideState: ObservableObject { @Published var opened = false }

/// The steps to choose the screen saver in System Settings, with the controls drawn the way they look there.
/// The quoted labels are Apple's own words in each language.
struct ScreenSaverGuide: View {
    let newPane: Bool
    let open: () -> Void
    let close: () -> Void
    // (a state object, like everywhere in this file: this toolchain cannot expand @State)
    @StateObject private var state = GuideState()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Turn on the screen saver")).font(.title2.weight(.semibold))
                Text(L("It is installed. macOS wants you to choose it once."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 14) {
                step(1, L("Click Continue. System Settings opens at Screen Saver."))
                if newPane {
                    step(2, L("Set Use Screen Saver to Custom.")) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Use Screen Saver")).lineLimit(1)
                            HStack(spacing: 10) {
                                radio(L("Automatic"), on: false).padding(.leading, 7)
                                radio(L("Custom"), on: true)
                                    .padding(.horizontal, 7).padding(.vertical, 4)
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.accentColor, lineWidth: 2))
                                Spacer(minLength: 0)
                            }
                        }
                        .font(.callout)
                        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
                    }
                    step(3, L("Scroll to the very bottom of the list, to Other."))
                    step(4, L("Scroll that row all the way to the right and click Earth Now.")) {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(L("Other")).font(.callout.weight(.semibold))
                                Spacer()
                                Text(L("Show All")).font(.caption).foregroundStyle(.secondary)
                            }
                            HStack(alignment: .top, spacing: 8) {
                                ForEach(0..<2, id: \.self) { _ in tile(nil) }
                                Image(systemName: "arrow.right").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor).padding(.top, 14)
                                tile("Earth Now")
                                Spacer(minLength: 0)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
                    }
                    step(5, L("Click Done."))
                } else {
                    step(2, L("Pick Earth Now in the list of screen savers."))
                }
            }
            HStack {
                Spacer()
                if state.opened {
                    Button(L("Open Again")) { open() }
                    Button(L("Close")) { close() }.keyboardShortcut(.defaultAction)
                } else {
                    Button(L("Not Now")) { close() }
                    Button(L("Continue")) { state.opened = true; open() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.horizontal, 22).padding(.top, 30).padding(.bottom, 20)
        .frame(width: 380)
    }

    private func radio(_ title: String, on: Bool) -> some View {
        HStack(spacing: 5) {
            ZStack {
                Circle().fill(on ? Color.accentColor : Color.primary.opacity(0.12)).frame(width: 14, height: 14)
                if on { Circle().fill(.white).frame(width: 5, height: 5) }
            }
            Text(title).lineLimit(1).fixedSize()
        }
    }

    /// A tile of the list: grey for any other screen saver, ringed and named for ours.
    private func tile(_ name: String?) -> some View {
        VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(name == nil ? 0.12 : 0.22))
                .frame(width: 72, height: 46)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.accentColor, lineWidth: name == nil ? 0 : 2.5))
            if let name { Text(name).font(.caption).fixedSize() }
            else { Capsule().fill(Color.primary.opacity(0.12)).frame(width: 34, height: 6).padding(.top, 4) }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View { step(n, text) { EmptyView() } }

    private func step<Extra: View>(_ n: Int, _ text: String, @ViewBuilder extra: () -> Extra) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.callout.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.body).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                extra()
            }
        }
    }
}

// MARK: - Store

final class Store: ObservableObject {
    static let shared = Store()
    private let d = UserDefaults.standard

    @Published var config: EarthConfig { didSet { save("config", config) } }
    /// Live clouds are chosen but the source delivers nothing usable: the renderer shows static clouds meanwhile.
    @Published var liveCloudsDown = false
    @Published var customViews: [ViewPreset] { didSet { save("customViews", customViews) } }
    @Published var recentPlaces: [Place] { didSet { save("recentPlaces", recentPlaces) } }
    /// Last place per planet, so switching back returns to where you were
    @Published var bodyPlaces: [String: Place] { didSet { save("bodyPlaces", bodyPlaces) } }

    /// Views available for the current planet (the ISS views only exist on Earth)
    var allViews: [ViewPreset] {
        (ViewPreset.builtins + customViews).filter {
            (!$0.earthOnly || config.currentBody == .earth) && (showsPlanets || $0.motion != .earthMoon)
        }
    }
    /// "Whole Earth" reads oddly on Saturn
    func title(of v: ViewPreset) -> String {
        v.builtin && v.name == L("Whole Earth") && config.currentBody != .earth ? L("Whole Globe") : v.name
    }
    var currentView: ViewPreset? { allViews.first { $0.matches(config) } }

    private init() {
        Store.migrateFromLiveEarth()
        func load<T: Decodable>(_ key: String, _ fallback: T) -> T {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let v = try? JSONDecoder().decode(T.self, from: data) else { return fallback }
            return v
        }
        var loaded = load("config", EarthConfig())
        if !showsPlanets {
            if loaded.body != nil { loaded.body = .earth }  // keep nil from version 1 as it is
            if loaded.motion == .earthMoon || loaded.motion == .fromEarth { loaded.motion = .orbit }
        }
        config = loaded
        bodyPlaces = load("bodyPlaces", [:])
        customViews = load("customViews", [])
        recentPlaces = load("recentPlaces", [])
        earthLeft = UserDefaults.standard.bool(forKey: "earthLeft")  // re-read after migration
    }

    /// Take over settings from earlier bundle IDs (local.earthnow, and local.liveearth
    /// from before the rename) so updating keeps the user's views and place.
    private static func migrateFromLiveEarth() {
        let d = UserDefaults.standard
        guard d.object(forKey: "config") == nil else { return }
        for suite in ["local.earthnow", "local.liveearth"] {
            guard let old = UserDefaults(suiteName: suite), old.object(forKey: "config") != nil else { continue }
            for key in ["config", "customViews", "recentPlaces", "earthLeft"] {
                if let v = old.object(forKey: key) { d.set(v, forKey: key) }
            }
            return
        }
    }

    private func save<T: Encodable>(_ key: String, _ value: T) {
        d.set(try? JSONEncoder().encode(value), forKey: key)
    }

    func setPlace(_ p: Place) {
        config.lat = p.lat; config.lon = p.lon; config.place = p.name
        if config.currentBody == .earth, !Place.quick.contains(where: { $0.name == p.name }) {
            recentPlaces.removeAll { $0.name == p.name }
            recentPlaces.insert(p, at: 0)
            recentPlaces = Array(recentPlaces.prefix(6))
        }
    }

    func isPinned(lat: Double, lon: Double) -> Bool {
        config.pins.contains { abs($0.lat - lat) < 0.01 && abs($0.lon - lon) < 0.01 }
    }
    var canPin: Bool { config.pins.count < Pin.limit }

    /// `name`: a name of one's own (a friend, anything); without it the marker carries the name of the place.
    func pin(_ p: Place, name: String? = nil, icon: String? = nil) {
        guard canPin, !isPinned(lat: p.lat, lon: p.lon) else { return }
        config.pins.append(Pin(name: name ?? p.name, lat: p.lat, lon: p.lon, tz: p.tz, place: p.name, icon: icon))
        config.showPins = true
    }

    /// Preferred side for mirrorable views (e.g. "Side View")
    @Published var earthLeft: Bool = UserDefaults.standard.bool(forKey: "earthLeft") {
        didSet {
            d.set(earthLeft, forKey: "earthLeft")
            if let v = currentView, v.mirrorable == true { v.apply(to: &config, left: earthLeft) }
        }
    }

    func applyView(_ v: ViewPreset) { v.apply(to: &config, left: earthLeft) }

    func setBody(_ b: Planet) {
        let old = config.currentBody
        guard b != old else { return }
        bodyPlaces[old.rawValue] = Place(name: config.place, lat: config.lat, lon: config.lon)
        var c = config
        c.body = b
        let p = bodyPlaces[b.rawValue] ?? b.places[0]
        c.lat = p.lat; c.lon = p.lon; c.place = p.name
        if !Motion.options(for: b).contains(c.motion) { c.motion = .orbit }
        config = c
    }

    func saveCurrentView(named name: String) {
        let c = config
        customViews.append(ViewPreset(name: name, zoom: c.zoom, pitch: c.pitch, heading: c.heading,
                                      tilt: c.tilt, fov: c.fov, x: c.x, y: c.y))
    }
}

// MARK: - Serve the web page from the app bundle via a custom URL scheme
// (file:// does not allow ES modules; earth://app/... behaves like a web server.)

final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    let root: URL
    init(root: URL) { self.root = root }

    /// earth://app/remote/sdo/<file>: today's image of the Sun from NASA's Solar Dynamics Observatory.
    /// Loaded here because NASA's server doesn't allow browser requests from other sites.
    private static let sdoFiles: Set<String> = ["latest_2048_0304.jpg", "latest_1024_HMIIC.jpg"]
    private var stopped = Set<ObjectIdentifier>()

    private func remote(_ url: URL, name: String, task: WKURLSchemeTask) {
        guard Self.sdoFiles.contains(name),
              let source = URL(string: "https://sdo.gsfc.nasa.gov/assets/img/latest/\(name)") else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let id = ObjectIdentifier(task)
        URLSession.shared.dataTask(with: source) { [weak self] data, response, _ in
            DispatchQueue.main.async {
                guard let self, !self.stopped.contains(id) else { return }
                guard let data, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    task.didFailWithError(URLError(.badServerResponse)); return
                }
                task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                headerFields: ["Content-Type": "image/jpeg", "Access-Control-Allow-Origin": "*"])!)
                task.didReceive(data)
                task.didFinish()
            }
        }.resume()
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        if url.path.hasPrefix("/remote/sdo/") { return remote(url, name: url.lastPathComponent, task: task) }
        if url.path.hasPrefix("/ultra/") { return serve(url, base: UltraPack.shared.directory, path: String(url.path.dropFirst("/ultra/".count)), task: task) }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        let file = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        guard file.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": mime, "Access-Control-Allow-Origin": "*"])!
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { stopped.insert(ObjectIdentifier(task)) }

    /// A file from a folder outside the bundle (the Ultra detail pack)
    private func serve(_ url: URL, base: URL, path: String, task: WKURLSchemeTask) {
        let file = base.appendingPathComponent(path).standardizedFileURL
        guard file.path.hasPrefix(base.standardizedFileURL.path), let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                        headerFields: ["Content-Type": mime, "Access-Control-Allow-Origin": "*"])!)
        task.didReceive(data)
        task.didFinish()
    }
}

final class JSLogger: NSObject, WKScriptMessageHandler {
    static let shared = JSLogger()
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        FileHandle.standardError.write("[web] \(m.body)\n".data(using: .utf8)!)
    }
}

/// The renderer reports states the settings should show, e.g. that live clouds are not available right now.
final class WebStatus: NSObject, WKScriptMessageHandler {
    static let shared = WebStatus()
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let s = m.body as? String else { return }
        if s == "clouds:fallback" { Store.shared.liveCloudsDown = true }
        if s == "clouds:ok" { Store.shared.liveCloudsDown = false }
    }
}

/// All Earth views (desktop windows + preview) – they receive changes live.
final class EarthViews {
    static let shared = EarthViews()
    private let views = NSHashTable<WKWebView>.weakObjects()
    private let webRoot = Bundle.main.resourceURL!.appendingPathComponent("web")
    private var sub: AnyCancellable?

    private init() {
        sub = Store.shared.$config
            .removeDuplicates()
            // DispatchQueue, not RunLoop: the run loop's default mode stands still while the menu bar menu is open,
            // and the desktop has to follow what is chosen there.
            .throttle(for: .milliseconds(30), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] c in self?.eval("window.applyConfig && applyConfig(\(c.json))") }
    }

    func make(frame: NSRect) -> WKWebView {
        let conf = WKWebViewConfiguration()
        conf.setURLSchemeHandler(BundleSchemeHandler(root: webRoot), forURLScheme: "earth")
        let ucc = conf.userContentController
        ucc.add(JSLogger.shared, name: "log")
        ucc.add(WebStatus.shared, name: "status")
        // Debug/screenshots: EARTHNOW_TIME=2026-06-21T15:00:00Z starts the simulation at that moment
        let startTime = ProcessInfo.processInfo.environment["EARTHNOW_TIME"].map { "window.__startTime = \"\($0)\";" } ?? ""
        ucc.addUserScript(WKUserScript(source: """
            \(startTime)
            window.__initialConfig = Object.assign(\(Store.shared.config.json), {ultraBase: "\(UltraPack.shared.rendererBase)"});
            const _l = m => window.webkit.messageHandlers.log.postMessage(String(m));
            addEventListener('error', e => _l('error: ' + e.message + ' @ ' + e.filename + ':' + e.lineno));
            addEventListener('unhandledrejection', e => _l('rejection: ' + e.reason));
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: frame, configuration: conf)
        web.setValue(false, forKey: "drawsBackground")
        if #available(macOS 13.3, *) { web.isInspectable = true }
        web.load(URLRequest(url: URL(string: "earth://app/index.html")!))
        views.add(web)
        return web
    }

    func eval(_ js: String) { views.allObjects.forEach { $0.evaluateJavaScript(js) } }

    /// Screens asleep → pause everything
    var screensAsleep = false { didSet { updatePause() } }

    /// Each view pauses while its window is fully covered or closed
    /// (full-screen apps, closed settings window, screens off).
    func updatePause() {
        for web in views.allObjects {
            let visible = web.window.map { $0.isVisible && $0.occlusionState.contains(.visible) } ?? false
            web.evaluateJavaScript("window.setPaused && setPaused(\(screensAsleep || !visible))")
        }
    }
}

// MARK: - Place search (Apple Maps)

final class PlaceSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var query = "" { didSet { update() } }
    @Published var results: [MKLocalSearchCompletion] = []
    @Published var busy = false
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    private func update() {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { results = []; return }
        completer.queryFragment = query
    }

    func completerDidUpdateResults(_ c: MKLocalSearchCompleter) { results = Array(c.results.prefix(6)) }
    func completer(_ c: MKLocalSearchCompleter, didFailWithError error: Error) { results = [] }

    func resolve(_ completion: MKLocalSearchCompletion, done: @escaping (Place) -> Void) {
        busy = true
        MKLocalSearch(request: .init(completion: completion)).start { [weak self] resp, _ in
            self?.busy = false
            guard let item = resp?.mapItems.first else { return }
            let coord: CLLocationCoordinate2D
            if #available(macOS 26.0, *) { coord = item.location.coordinate } else { coord = item.placemark.coordinate }
            done(Place(name: completion.title, lat: coord.latitude, lon: coord.longitude, tz: item.timeZone?.identifier))
            self?.query = ""
            self?.results = []
        }
    }

    /// The name of the place and the time zone at a coordinate (asks Apple Maps); nil for what can't be found out.
    static func lookUp(lat: Double, lon: Double, done: @escaping (_ name: String?, _ tz: String?) -> Void) {
        let loc = CLLocation(latitude: lat, longitude: lon)
        if #available(macOS 26.0, *), let req = MKReverseGeocodingRequest(location: loc) {
            req.getMapItems { items, _ in
                let item = items?.first
                DispatchQueue.main.async { done(item?.addressRepresentations?.cityName ?? item?.name, item?.timeZone?.identifier) }
            }
        } else {
            CLGeocoder().reverseGeocodeLocation(loc) { marks, _ in
                let m = marks?.first
                DispatchQueue.main.async { done(m?.locality ?? m?.name, m?.timeZone?.identifier) }
            }
        }
    }
}

// MARK: - Settings window

struct EarthPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { EarthViews.shared.make(frame: .zero) }
    func updateNSView(_ v: WKWebView, context: Context) {}
}

// @State needs the Xcode macro plugin – with the Command Line Tools we use ObservableObject
/// The categories below the live preview: one page each, so nothing needs long scrolling.
enum SettingsTab: String, CaseIterable, Identifiable {
    case view, place, camera, display, quality
    var id: String { rawValue }
    var title: String {
        switch self {
        case .view: return L("View")
        case .place: return L("Places & Motion")
        case .camera: return L("Zoom & Framing")
        case .display: return L("Display")
        case .quality: return L("Quality")
        }
    }
    var symbol: String {
        switch self {
        case .view: return "globe.europe.africa"
        case .place: return "mappin.and.ellipse"
        case .camera: return "camera.viewfinder"
        case .display: return "eye"
        case .quality: return "speedometer"
        }
    }
    var color: Color {
        switch self {
        case .view: return .blue
        case .place: return .red
        case .camera: return .indigo
        case .display: return .purple
        case .quality: return .orange
        }
    }
}

/// A white symbol on a coloured, rounded square: the icon style of System Settings.
struct SettingsBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 26
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: [color.opacity(0.82), color], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white))
    }
}

final class SettingsUIState: ObservableObject {
    @Published var naming = false
    @Published var newViewName = ""
    /// The search field for a new marker is open
    @Published var addingPin = false
    @Published var newPinName = ""
    @Published var newPinIcon: String? = nil
    /// Debug/CI: EARTHNOW_SETTINGS_TAB=<name> opens that page; EARTHNOW_SETTINGS_SCROLL=bottom opens "Display",
    /// which used to be the end of the long list.
    @Published var tab: SettingsTab = {
        let env = ProcessInfo.processInfo.environment
        if let t = env["EARTHNOW_SETTINGS_TAB"].flatMap(SettingsTab.init(rawValue:)) { return t }
        return env["EARTHNOW_SETTINGS_SCROLL"] == "bottom" ? .display : .view
    }()
}

struct SettingsView: View {
    @ObservedObject var store = Store.shared
    @StateObject var search = PlaceSearch()
    /// The search under "Markers", separate from the one for the main place
    @StateObject var pinSearch = PlaceSearch()
    private enum AddField { case name, place }
    @FocusState private var addFocus: AddField?
    @StateObject var ui = SettingsUIState()

    var body: some View {
        VStack(spacing: 0) {
            EarthPreview()
                .frame(height: 300)
                .overlay(alignment: .bottomLeading) {
                    Text(L("Preview – changes apply to your desktop right away"))
                        .font(.caption).foregroundStyle(.white.opacity(0.6)).padding(10)
                }
            tabBar
            Form {
                switch ui.tab {
                case .view:
                    if showsPlanets { bodySection }
                    viewSection
                case .place:
                    placeSection
                    if store.config.currentBody == .earth { pinSection }
                case .camera: cameraSection
                case .display: displaySection
                case .quality: qualitySection
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 560)
        .frame(minHeight: 640)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { t in
                let active = ui.tab == t
                Button { ui.tab = t } label: {
                    VStack(spacing: 6) {
                        SettingsBadge(symbol: t.symbol, color: t.color, size: 24)
                        Text(t.title).font(.system(size: 11, weight: active ? .semibold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(active ? Color.white : Color.primary.opacity(0.75))
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(active ? Color.accentColor : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 2)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // A row title with its coloured symbol in front
    private func row(_ title: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            SettingsBadge(symbol: symbol, color: color)
            Text(title)
        }
    }

    // Planet
    private var bodySection: some View {
        Section {
            // All bodies share the width of the window, so none is cut off.
            HStack(spacing: 3) {
                ForEach(Planet.allCases) { b in
                    let active = store.config.currentBody == b
                    Button { store.setBody(b) } label: {
                        VStack(spacing: 5) {
                            Group {
                                if let img = b.thumbnail { Image(nsImage: img).resizable().interpolation(.high) }
                                else { Image(systemName: "circle.fill").resizable().foregroundStyle(.secondary) }
                            }
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(b.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 62)
                        .background(RoundedRectangle(cornerRadius: 10)
                            .fill(active ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.1)))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(active ? Color.accentColor : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        } header: { Text(L("Celestial Body")) }
    }

    // View
    private var viewSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.allViews) { v in
                        let active = store.currentView?.id == v.id
                        Button { store.applyView(v) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: v.symbol).font(.system(size: 22))
                                Text(store.title(of: v)).font(.caption).lineLimit(1)
                            }
                            .frame(width: 92, height: 64)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(active ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.1)))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? Color.accentColor : .clear, lineWidth: 2))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if !v.builtin {
                                Button(L("Delete View"), role: .destructive) {
                                    store.customViews.removeAll { $0.id == v.id }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            if store.currentView?.mirrorable == true {
                Picker(L("Earth Position"), selection: $store.earthLeft) {
                    Label(L("Left"), systemImage: "circle.lefthalf.filled").tag(true)
                    Label(L("Right"), systemImage: "circle.righthalf.filled").tag(false)
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Text(store.currentView == nil ? L("Custom setting (not saved yet)")
                                              : L("Right-click a custom view to delete it"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L("Save as View…")) { ui.newViewName = ""; ui.naming = true }
                    .disabled(store.currentView != nil)
            }
        } header: { Text(L("View")) }
        .alert(L("Save View"), isPresented: $ui.naming) {
            TextField(L("Name"), text: $ui.newViewName)
            Button(L("Save")) {
                let name = ui.newViewName.trimmingCharacters(in: .whitespaces)
                store.saveCurrentView(named: name.isEmpty ? L("My View") : name)
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: { Text(L("Saves zoom, tilt and framing as a custom view.")) }
    }

    // Place & motion
    // The main place (the camera circles it or stays above it) and the motion
    private var placeSection: some View {
        Section {
            if store.config.currentBody == .earth {
                HStack(spacing: 8) {
                    Text(store.config.place)
                    Text("\(coord(store.config.lat, "N", "S")), \(coord(store.config.lon, L("E"), "W"))").foregroundStyle(.secondary)
                    Spacer()
                    if store.isPinned(lat: store.config.lat, lon: store.config.lon) {
                        Label(L("Marker Set"), systemImage: "checkmark").font(.callout).foregroundStyle(.secondary)
                    } else {
                        Button { pinCurrentPlace() } label: { Label(L("Add Marker"), systemImage: "plus") }
                            .controlSize(.small).disabled(!store.canPin)
                    }
                }
                TextField(L("Search Place"), text: $search.query, prompt: Text(L("Search for a city, country or address…")))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                ForEach(search.results, id: \.self) { r in
                    searchResult(r) { search.resolve(r) { store.setPlace($0) } }
                }
            } else {
                LabeledContent(L("Current Place")) {
                    Text("\(store.config.place)  ·  \(coord(store.config.lat, "N", "S")), \(coord(store.config.lon, L("E"), "W"))")
                        .foregroundStyle(.secondary)
                }
            }
            if store.config.currentBody != .sun {
                placeChips(store.config.currentBody == .earth ? Place.quick + store.recentPlaces : store.config.currentBody.places)
            }
            if !store.config.motion.isSpecialView && !Motion.options(for: store.config.currentBody).isEmpty {
                Picker(L("Motion"), selection: $store.config.motion) {
                    ForEach(Motion.options(for: store.config.currentBody)) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Text(store.config.motion.help(for: store.config.currentBody)).font(.caption).foregroundStyle(.secondary)
            if store.config.motion == .orbit {
                slider(L("Speed"), $store.config.speed, 0.02...3, log: true,
                       format: { String(format: L("%.0f min per orbit"), 360 / $0 / 60) })
            }
        } header: { if store.config.currentBody == .earth { Text(L("Main Place")) } }
    }

    private func searchResult(_ r: MKLocalSearchCompletion, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading) {
                Text(r.title)
                if !r.subtitle.isEmpty { Text(r.subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // Markers: further places shown on the globe with a name and their local time. Independent of the main place.
    private var pinSection: some View {
        Section {
            if !store.config.pins.isEmpty {
                Toggle(isOn: $store.config.showPins) { row(L("Show Markers on the Globe"), "mappin", .red) }
            }
            ForEach(store.config.pins) { p in
                HStack(spacing: 10) {
                    iconMenu(p.icon) { setIcon($0, of: p) }
                    TextField(L("Name"), text: Binding(
                        get: { p.name },
                        set: { name in
                            if let i = store.config.pins.firstIndex(where: { $0.id == p.id }) { store.config.pins[i].name = name }
                        }), prompt: Text(p.place ?? L("Name")))
                        .textFieldStyle(.roundedBorder).labelsHidden()
                    // Fixed columns, so every row looks the same: name, place, local time
                    Text(p.place ?? "").foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                        .frame(width: 120, alignment: .leading).help(p.place ?? "")
                    TimelineView(.everyMinute) { ctx in
                        Text(p.tz.flatMap { TimeZone(identifier: $0) }.map { Pin.clock(ctx.date, $0) } ?? "")
                            .monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                            .frame(width: 78, alignment: .trailing)
                    }
                    Button { store.config.pins.removeAll { $0.id == p.id } } label: { Image(systemName: "minus.circle.fill") }
                        .buttonStyle(.borderless).foregroundStyle(.secondary).help(L("Remove"))
                }
            }
            if ui.addingPin {
                // A new marker: a name of one's own (free text) and where it is
                HStack {
                    iconMenu(ui.newPinIcon) { ui.newPinIcon = $0 }
                    TextField(L("Name"), text: $ui.newPinName, prompt: Text(L("Name, such as a friend's (optional)")))
                        .textFieldStyle(.roundedBorder).labelsHidden().focused($addFocus, equals: .name)
                        .onSubmit { addFocus = .place }
                        .onExitCommand { stopAdding() }
                    Button(L("Cancel")) { stopAdding() }
                }
                TextField(L("Search Place"), text: $pinSearch.query, prompt: Text(L("Where? Search for a city or address…")))
                    .textFieldStyle(.roundedBorder).labelsHidden().focused($addFocus, equals: .place)
                    .onExitCommand { stopAdding() }
                ForEach(pinSearch.results, id: \.self) { r in
                    searchResult(r) {
                        let name = ui.newPinName.trimmingCharacters(in: .whitespaces)
                        pinSearch.resolve(r) { store.pin($0, name: name.isEmpty ? nil : name, icon: ui.newPinIcon); stopAdding() }
                    }
                }
            } else {
                Button { ui.addingPin = true; addFocus = .name } label: { Label(L("Add Marker…"), systemImage: "plus.circle.fill") }
                    .buttonStyle(.borderless).disabled(!store.canPin)
            }
        } header: { Text(L("Markers")).onAppear { fillMissingPlaces() } } footer: {
            Text(String(format: L("Each marker shows a name of your choice and the local time on the globe. Markers don't change the view. Up to %d markers."), Pin.limit))
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func iconMenu(_ current: String?, set: @escaping (String?) -> Void) -> some View {
        PinIconPicker(current: current, set: set)
    }

    private func stopAdding() {
        ui.addingPin = false
        ui.newPinName = ""
        ui.newPinIcon = nil
        pinSearch.query = ""
    }

    private func setIcon(_ icon: String?, of p: Pin) {
        if let i = store.config.pins.firstIndex(where: { $0.id == p.id }) { store.config.pins[i].icon = icon }
    }

    private func pinCurrentPlace() {
        let c = store.config
        var place = Place(name: c.place, lat: c.lat, lon: c.lon)
        if let known = store.recentPlaces.first(where: { $0.name == c.place && $0.lat == c.lat && $0.lon == c.lon })?.tz {
            place.tz = known
            return store.pin(place)
        }
        PlaceSearch.lookUp(lat: c.lat, lon: c.lon) { _, tz in
            place.tz = tz
            store.pin(place)
        }
    }

    /// Markers from the first test builds carry no place; ask once, so every row can show where it is.
    private func fillMissingPlaces() {
        for p in store.config.pins where p.place == nil {
            PlaceSearch.lookUp(lat: p.lat, lon: p.lon) { name, tz in
                guard let i = store.config.pins.firstIndex(where: { $0.id == p.id }), store.config.pins[i].place == nil else { return }
                store.config.pins[i].place = name ?? p.name
                if store.config.pins[i].tz == nil { store.config.pins[i].tz = tz }
            }
        }
    }

    private func placeChips(_ places: [Place]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(places) { p in
                    Button(p.name) { store.setPlace(p) }
                        .buttonStyle(.bordered)
                        .tint(store.config.place == p.name ? .accentColor : nil)
                }
            }
        }
    }

    // Camera / zoom
    private var cameraSection: some View {
        Section {
            slider(L("Zoom"), $store.config.zoom, 0.15...8, log: true, format: { String(format: "%.2f×", $0) })
            slider(L("Pitch"), $store.config.pitch, 0...85, format: { "\(Int($0))°" })
            slider(L("Heading"), $store.config.heading, -180...180, format: { "\(Int($0))°" })
            slider(L("Rotation"), $store.config.tilt, -60...60, format: { "\(Int($0))°" })
            slider(L("Field of View"), $store.config.fov, 12...75, format: { "\(Int($0))°" })
            slider(L("Horizontal"), $store.config.x, -1.5...1.5, format: { String(format: "%+.2f", $0) })
            slider(L("Vertical"), $store.config.y, -1.5...1.5, format: { String(format: "%+.2f", $0) })
        }
    }

    private var displaySection: some View {
        Section {
            // Every setting is always shown, whichever body is selected: nobody should have to step through
            // the bodies to find a switch. The footer says that some only affect Earth or the Sun.
            Picker(selection: $store.config.clouds) {
                ForEach(CloudMode.allCases) { Text($0.title).tag($0) }
            } label: { row(L("Clouds"), "cloud.fill", .cyan) }
            .pickerStyle(.segmented)
            if store.config.clouds == .live && store.liveCloudsDown {
                Label(L("Live clouds are not available right now. Showing static clouds until they are back."), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle(isOn: $store.config.iss) { row(L("Show the ISS (live position)"), "dot.radiowaves.up.forward", .gray) }
            if store.config.iss { Toggle(isOn: $store.config.issPath) { row(L("Show its orbit"), "circle.dashed", .gray) } }
            Toggle(isOn: $store.config.skyLabels) { row(L("Show constellations & deep-sky objects"), "sparkles", .indigo) }
                .help(L("Draws the constellation figures with their names and marks nebulae, star clusters and galaxies"))
            // Without planets (version 1.1) this switch only shows or hides Earth's auroras.
            Toggle(isOn: $store.config.fx) { row(showsPlanets ? L("Aurora & storm animations") : L("Show auroras (live from NOAA)"), "wand.and.stars", .green) }
            Toggle(isOn: $store.config.hud) { row(L("Show time & sun position"), "clock.fill", .orange) }
            if ScreenSaverInstaller.shared.available { ScreenSaverRow() }
        } footer: {
            if showsPlanets && store.config.currentBody != .earth { onlySomeBodiesNote.padding(.bottom, 4) }
            // Credits (EUMETSAT requires this notice when its cloud data is shown)
            VStack(alignment: .leading, spacing: 4) {
                Text(showsPlanets
                     ? L("Earth imagery: NASA Blue Marble & Black Marble · Live clouds: matteason/live-cloud-maps, contains modified EUMETSAT data · Planets & Moon: Solar System Scope (CC BY 4.0) · Pluto: NASA/JHUAPL/SwRI · Sun: NASA/SDO · Aurora: NOAA SWPC · ISS: NASA, orbit from CelesTrak · 3D: three.js")
                     : L("Earth imagery: NASA Blue Marble & Black Marble · Live clouds: matteason/live-cloud-maps, contains modified EUMETSAT data · Aurora: NOAA SWPC · ISS: NASA, orbit from CelesTrak · 3D: three.js"))
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(L("Stars: Yale Bright Star Catalogue. Milky Way: NASA/Goddard SVS, Gaia DR2: ESA/Gaia/DPAC. Constellations and deep-sky objects: d3-celestial (BSD 3-Clause)."))
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Which version is installed (also in "About Earth Now"): needed to compare with "Check for Updates…"
                Text("Earth Now " + appVersion)
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .multilineTextAlignment(.leading)   // wrapped lines start at the left edge too
        }
    }

    // Everything that costs graphics power, memory or battery, in one place
    private var qualitySection: some View {
        Section {
            Group {
                Picker(selection: $store.config.detail) {
                    ForEach(TextureDetail.allCases) { Text($0.title).tag($0) }
                } label: { row(L("Texture detail"), "square.stack.3d.up.fill", .blue) }
                .pickerStyle(.segmented)
                .help(L("High: sharper night lights and clouds in 8K – uses more graphics memory"))
                // The cost of each level, always visible (not only as a tooltip)
                if store.config.detail != .standard {
                    Text(store.config.detail == .high
                         ? L("High: sharper night lights and clouds in 8K – uses more graphics memory")
                         : L("Ultra: NASA's maps in full resolution around the place you look at – uses the most graphics memory"))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if store.config.detail == .ultra { UltraPackRow() }
                if store.config.clouds != .off {
                    Toggle(isOn: $store.config.clouds3d) { row(L("3D clouds (uses more graphics power)"), "cloud.fill", .cyan) }
                        .help(L("Gives the clouds height, a sunlit and a shaded side, and adds fine towers inside dense clouds. The fine structure is modelled, not measured."))
                }
                if store.config.fx {
                    Toggle(isOn: $store.config.aurora3d) { row(L("3D auroras (uses more graphics power)"), "wand.and.stars", .green) }
                }
            }
            if showsPlanets {
                Toggle(isOn: $store.config.sun3d) { row(L("3D Sun with solar storms (uses more graphics power)"), "sun.max.fill", .orange) }
                    .help(L("Shows the Sun as it looks in hydrogen light, with a flowing surface and prominences. The motion is modelled; where the active regions sit on the side facing Earth comes from NASA's current image."))
            }
            Toggle(isOn: Binding(get: { store.config.fps == 60 }, set: { store.config.fps = $0 ? 60 : 30 })) {
                row(L("Maximum quality (60 fps, full resolution – uses more battery)"), "bolt.fill", .yellow)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Everything here costs graphics power, memory or battery."))
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                if showsPlanets && store.config.currentBody != .earth { onlySomeBodiesNote }
            }
        }
    }

    private var onlySomeBodiesNote: some View {
        Text(L("Some settings only affect Earth or the Sun."))
            .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        log: Bool = false, format: @escaping (Double) -> String) -> some View {
        // Logarithmic slider (zoom, speed): fine control at small values
        let b: Binding<Double> = log
            ? Binding(get: { Foundation.log(value.wrappedValue) }, set: { value.wrappedValue = exp($0) })
            : value
        let r = log ? Foundation.log(range.lowerBound)...Foundation.log(range.upperBound) : range
        return LabeledContent(title) {
            HStack {
                Slider(value: b, in: r)
                Text(format(value.wrappedValue)).monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 110, alignment: .trailing)
            }
        }
    }

    private func coord(_ v: Double, _ pos: String, _ neg: String) -> String {
        String(format: "%.2f° %@", abs(v), v >= 0 ? pos : neg)
    }
}

/// The icon of a marker: a button showing the current sign; a click opens a small grid with every sign to pick from.
/// (A system menu would be simpler, but macOS leaves the pictures out of its entries.)
final class PopoverState: ObservableObject { @Published var open = false }

struct PinIconPicker: View {
    let current: String?
    let set: (String?) -> Void
    // (a state object, like everywhere in this file: this toolchain cannot expand @State)
    @StateObject private var popover = PopoverState()

    /// Without an icon the globe shows a plain dot, so the picker shows one too.
    private static let none = "smallcircle.filled.circle"
    private var options: [(id: String?, symbol: String, title: String)] {
        [(nil, Self.none, L("No Icon"))] + Pin.icons.map { (Optional($0.id), $0.symbol, $0.title) }
    }

    var body: some View {
        Button { popover.open = true } label: {
            HStack(spacing: 3) {
                // a column of its own, so signs of different widths line up
                Image(systemName: Pin.icons.first { $0.id == current }?.symbol ?? Self.none).frame(width: 22, height: 20)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Icon"))
        .popover(isPresented: $popover.open, arrowEdge: .bottom) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 8), count: 3), spacing: 8) {
                ForEach(options, id: \.symbol) { o in
                    let active = o.id == current
                    Button { set(o.id); popover.open = false } label: {
                        Image(systemName: o.symbol).font(.system(size: 16))
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(active ? Color.accentColor : Color.primary.opacity(0.08)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(o.title)
                    .accessibilityLabel(o.title)
                }
            }
            .padding(14)
        }
    }
}

// MARK: - Menu bar panel

/// An SF Symbol fitted into a square, so that it sits in the exact middle of its round background.
/// (As text, every symbol brings its own margins and baseline and ends up slightly off centre.)
struct MenuSymbol: View {
    let name: String
    let size: CGFloat
    var body: some View {
        Image(systemName: name).resizable().scaledToFit().font(.system(size: size, weight: .semibold))
            .frame(width: size, height: size)
    }
}

/// Whether the pointer is over a row (an ObservableObject, see the note on @State at SettingsUIState)
final class HoverState: ObservableObject { @Published var on = false }

/// One row of the menu bar menu, like the rows in Apple's own menus (Sound, Weather):
/// a round icon that fills with the accent colour when the row is chosen.
struct MenuRow<Trailing: View>: View {
    let symbol: String
    let title: String
    let active: Bool
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing
    @StateObject private var hover = HoverState()
    var body: some View {
        HStack(spacing: 9) {
            Button(action: action) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle().fill(active ? Color.accentColor : Color.primary.opacity(0.1))
                        MenuSymbol(name: symbol, size: 14).foregroundStyle(active ? Color.white : Color.primary)
                    }
                    .frame(width: 24, height: 24)
                    Text(title).font(.system(size: 13)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
        .padding(.horizontal, 8).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(hover.on ? 0.08 : 0)))
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
extension MenuRow where Trailing == EmptyView {
    init(symbol: String, title: String, active: Bool, action: @escaping () -> Void) {
        self.init(symbol: symbol, title: title, active: active, action: action) { EmptyView() }
    }
}

/// One body in the row at the top of the menu. The chosen one has a ring in the text colour (white in
/// dark mode, black in light mode: readable on any wallpaper behind the glass); the one under the pointer grows a little.
struct MenuBodyTile: View {
    let planet: Planet
    let active: Bool
    let action: () -> Void
    /// Tells the panel which body the pointer is over, so the heading can name it
    var hovering: (Bool) -> Void = { _ in }
    @StateObject private var hover = HoverState()
    var body: some View {
        Button(action: action) {
            Group {
                // In the thumbnails the globe fills 87 % of the picture, with black around it. Enlarged by that
                // much, the globe's edge is the edge of the tile and the ring sits evenly around it.
                // (Saturn keeps its rings, the Sun its corona.)
                if let img = planet.thumbnail {
                    Image(nsImage: img).resizable().interpolation(.high)
                        .scaleEffect(planet == .saturn || planet == .sun ? 1 : 128.0 / 111.0)
                }
                else { Image(systemName: "circle.fill").resizable().foregroundStyle(.secondary) }
            }
            .frame(width: 20, height: 20)
            .clipShape(Circle())
            .scaleEffect(hover.on && !active ? 1.18 : 1)
            .padding(2.5)
            .overlay(Circle().stroke(active ? Color.primary : (hover.on ? Color.primary.opacity(0.35) : .clear),
                                     lineWidth: active ? 2 : 1.5))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0; hovering($0) }
        .help(planet.title)
        .accessibilityLabel(planet.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// A round switch with its name underneath, like the ones in Control Center.
struct MenuSwitch: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool
    var width: CGFloat = 68   // four fit side by side; fewer start at the left
    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(isOn ? Color.accentColor : Color.primary.opacity(0.1))
                    MenuSymbol(name: symbol, size: 18).foregroundStyle(isOn ? Color.white : Color.primary)
                }
                .frame(width: 34, height: 34)
                Text(title).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(Color.primary.opacity(0.85))
            }
            .frame(width: width)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? L("On") : L("Off"))
    }
}

/// The body under the pointer in the menu's top row
final class MenuPointer: ObservableObject { @Published var planet: Planet? }

/// What the plain rows at the bottom of the menu do (the app delegate fills these in)
struct MenuActions {
    var settings: () -> Void = {}
    var toggleLogin: () -> Void = {}
    var reload: () -> Void = {}
    var about: () -> Void = {}
    var updates: () -> Void = {}
    var support: () -> Void = {}
    var quit: () -> Void = {}
}

/// State the menu shows that does not live in the settings
final class MenuState: ObservableObject {
    static let shared = MenuState()
    @Published var opensAtLogin = false
}

/// A plain row like a standard menu item: text, optional checkmark, optional shortcut
struct MenuTextRow: View {
    let title: String
    var checked = false
    var shortcut = ""
    let action: () -> Void
    @StateObject private var hover = HoverState()
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).opacity(checked ? 1 : 0).frame(width: 12)
                Text(title).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
                Text(shortcut).font(.system(size: 13)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(hover.on ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

/// The menu bar menu: planet, view, motion, switches and the plain rows. It is a window of its own, not an
/// NSMenu: while an NSMenu is open the system holds back the web view's requests (the Ultra tiles never
/// arrived), and a window can stay open while you try things.
struct MenuPanel: View {
    @ObservedObject var store = Store.shared
    @ObservedObject var state = MenuState.shared
    @StateObject private var pointer = MenuPointer()
    var actions = MenuActions()
    /// Called when the list of rows changes (another planet has other views), so the window can resize.
    var bodyChanged: () -> Void = {}

    private func heading(_ text: String, detail: String? = nil) -> some View {
        HStack {
            Text(text).font(.system(size: 13, weight: .semibold))
            Spacer()
            if let detail { Text(detail).font(.system(size: 13)).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 4)
    }
    private var line: some View { Divider().padding(.horizontal, 8).padding(.vertical, 4) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsPlanets {
                // The heading names the body under the pointer (over Pluto it reads "Dwarf Planet"), else the chosen one
                let named = pointer.planet ?? store.config.currentBody
                heading(named.heading, detail: named.title)
                HStack(spacing: 0) {
                    ForEach(Planet.allCases) { b in
                        let active = store.config.currentBody == b
                        MenuBodyTile(planet: b, active: active, action: { store.setBody(b); bodyChanged() },
                                     hovering: { over in
                                         if over { pointer.planet = b } else if pointer.planet == b { pointer.planet = nil }
                                     })
                    }
                }
                .padding(.horizontal, 6).padding(.bottom, 3)
                line
            }
            heading(L("View"))
            ForEach(store.allViews) { v in
                let active = store.currentView?.id == v.id
                MenuRow(symbol: v.symbol, title: store.title(of: v), active: active, action: { store.applyView(v) }) {
                    if active, v.mirrorable == true {
                        // Which side the globe sits on
                        HStack(spacing: 4) {
                            ForEach([true, false], id: \.self) { left in
                                Button { store.earthLeft = left } label: {
                                    // Filled like the chosen row: white on the accent colour reads on any background
                                    MenuSymbol(name: left ? "circle.lefthalf.filled" : "circle.righthalf.filled", size: 12)
                                        .foregroundStyle(store.earthLeft == left ? Color.white : Color.primary)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(store.earthLeft == left ? Color.accentColor : Color.primary.opacity(0.1)))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(left ? L("Earth on Left") : L("Earth on Right"))
                                .accessibilityLabel(left ? L("Earth on Left") : L("Earth on Right"))
                            }
                        }
                    }
                }
            }
            line
            heading(L("Motion"))
            ForEach(Motion.allCases.filter { Motion.options(for: store.config.currentBody).contains($0) }) { mo in
                MenuRow(symbol: mo.symbol, title: mo.title, active: store.config.motion == mo) { store.config.motion = mo }
            }
            line
            // The switches you flip often; everything else is in the settings window.
            heading(L("Show"))
            HStack(alignment: .top, spacing: 0) {
                let body = store.config.currentBody
                // The markers get a switch once there is one to show; five switches sit a little closer together.
                let markers = body == .earth && !store.config.pins.isEmpty
                let w: CGFloat = markers ? 54.4 : 68
                if body == .earth { MenuSwitch(symbol: "antenna.radiowaves.left.and.right", title: "ISS", isOn: $store.config.iss, width: w) }
                if [.earth, .jupiter, .saturn].contains(body) {
                    MenuSwitch(symbol: "water.waves", title: body == .earth ? L("Auroras") : L("Animations"), isOn: $store.config.fx, width: w)
                }
                if markers { MenuSwitch(symbol: "mappin", title: L("Markers"), isOn: $store.config.showPins, width: w) }
                if body == .earth { MenuSwitch(symbol: "sparkles", title: L("Sky Labels"), isOn: $store.config.skyLabels, width: w) }
                MenuSwitch(symbol: "clock", title: L("Time"), isOn: $store.config.hud, width: w)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 2).padding(.top, 2).padding(.bottom, 4)
            line
            // The menu holds the quick settings; this row opens the window with all of them
            MenuTextRow(title: L("All Settings…"), shortcut: "⌘ ,", action: actions.settings)
            MenuTextRow(title: L("Open at Login"), checked: state.opensAtLogin, action: actions.toggleLogin)
            MenuTextRow(title: L("Reload"), shortcut: "⌘ R", action: actions.reload)
            line
            MenuTextRow(title: L("About Earth Now"), action: actions.about)
            MenuTextRow(title: L("Check for Updates…"), action: actions.updates)
            MenuTextRow(title: L("Support Earth Now…"), action: actions.support)
            MenuTextRow(title: L("Quit Earth Now"), shortcut: "⌘ Q", action: actions.quit)
        }
        .padding(.horizontal, 6).padding(.top, 4).padding(.bottom, 6)
        .frame(width: 290)
    }
}

/// The window that holds the menu. It can become key (for Escape and shortcuts) without activating the app.
final class MenuWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shows the menu under the menu bar icon and closes it on a click elsewhere, on Escape or when another app comes forward.
final class MenuWindowController {
    private var window: MenuWindow?
    private var host: NSHostingView<MenuPanel>?
    private var monitors: [Any] = []
    private weak var button: NSStatusBarButton?
    private let actions: MenuActions
    init(actions: MenuActions) { self.actions = actions }

    var isOpen: Bool { window?.isVisible == true }

    func toggle(from button: NSStatusBarButton) { isOpen ? close() : open(from: button) }

    private func open(from button: NSStatusBarButton) {
        self.button = button
        MenuState.shared.opensAtLogin = SMAppService.mainApp.status == .enabled
        var a = actions
        // Every plain row closes the menu first, like a standard menu item
        func closing(_ f: @escaping () -> Void) -> () -> Void { { [weak self] in self?.close(); f() } }
        a.settings = closing(actions.settings); a.toggleLogin = closing(actions.toggleLogin); a.reload = closing(actions.reload)
        a.about = closing(actions.about); a.updates = closing(actions.updates); a.support = closing(actions.support); a.quit = closing(actions.quit)
        let host = NSHostingView(rootView: MenuPanel(actions: a, bodyChanged: { [weak self] in
            DispatchQueue.main.async { self?.layout() }
        }))
        self.host = host
        // Behind the content: the system's glass (macOS 26 and later), before that the menu material
        let back: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 13
            glass.contentView = host
            back = glass
        } else {
            let fx = NSVisualEffectView()
            fx.material = .menu; fx.blendingMode = .behindWindow; fx.state = .active
            fx.wantsLayer = true; fx.layer?.cornerRadius = 10; fx.layer?.cornerCurve = .continuous; fx.layer?.masksToBounds = true
            host.translatesAutoresizingMaskIntoConstraints = false
            fx.addSubview(host)
            NSLayoutConstraint.activate([host.leadingAnchor.constraint(equalTo: fx.leadingAnchor), host.trailingAnchor.constraint(equalTo: fx.trailingAnchor),
                                         host.topAnchor.constraint(equalTo: fx.topAnchor), host.bottomAnchor.constraint(equalTo: fx.bottomAnchor)])
            back = fx
        }
        let w = MenuWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = true
        w.level = .popUpMenu
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        w.isReleasedWhenClosed = false
        w.contentView = back
        window = w
        layout()
        w.makeKeyAndOrderFront(nil)
        // after the click has ended, or the button drops the highlight again
        DispatchQueue.main.async { [weak self] in if self?.isOpen == true { button.highlight(true) } }
        // Close on a click anywhere else …
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in self?.close() }) { monitors.append(m) }
        // … on Escape, and run the shortcuts the rows show
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown], handler: { [weak self] e in
            guard let self, self.isOpen else { return e }
            if e.type != .keyDown {
                // A click in one of the app's other windows closes the menu; a click on the menu bar icon is left to its own action
                if e.window !== self.window && e.window !== self.button?.window { self.close() }
                return e
            }
            if e.keyCode == 53 { self.close(); return nil }
            if e.modifierFlags.contains(.command), let k = e.charactersIgnoringModifiers {
                if k == "," { self.close(); self.actions.settings(); return nil }
                if k == "r" { self.close(); self.actions.reload(); return nil }
                if k == "q" { self.actions.quit(); return nil }
            }
            return e
        }) { monitors.append(m) }
        NotificationCenter.default.addObserver(self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc private func spaceChanged() { close() }

    /// Size from the content, top left corner under the menu bar icon, kept on the screen
    private func layout() {
        guard let w = window, let host, let bw = button?.window else { return }
        let size = host.fittingSize
        let anchor = bw.frame
        let screen = (bw.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        var x = anchor.minX
        if x + size.width > screen.maxX - 8 { x = screen.maxX - 8 - size.width }
        w.setFrame(NSRect(x: max(screen.minX + 8, x), y: anchor.minY - 5 - size.height, width: size.width, height: size.height), display: true)
    }

    func close() {
        guard window != nil else { return }
        monitors.forEach { NSEvent.removeMonitor($0) }; monitors = []
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        button?.highlight(false)
        window?.orderOut(nil); window = nil; host = nil
    }
}

// MARK: - App

/// "About Earth Now": a picture from the app's own renderer (night side with the aurora), the icon,
/// the version and the credits with room around the text.
struct AboutView: View {
    let credits: String
    private let picture: NSImage? = Bundle.main.url(forResource: "about-earth", withExtension: "jpg").flatMap { NSImage(contentsOf: $0) }
    private let ground = Color(red: 0.03, green: 0.035, blue: 0.05)
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if let picture {
                    Image(nsImage: picture).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 400, height: 200).clipped()
                } else {
                    ground.frame(width: 400, height: 200)
                }
                LinearGradient(colors: [ground.opacity(0), ground], startPoint: .top, endPoint: .bottom).frame(height: 90)
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 4)
                    .offset(y: 30)
            }
            .frame(height: 200)
            Text("Earth Now").font(.system(size: 22, weight: .semibold)).padding(.top, 42)
            Text("Version " + appVersion).font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)
            ScrollView {
                Text(credits).font(.system(size: 11)).lineSpacing(3).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 28).padding(.vertical, 18)
            }
            Divider().opacity(0.5)
            Text(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? "Henning Sobota · MIT License")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.horizontal, 28).padding(.vertical, 16)
        }
        .frame(width: 400)
        .frame(maxHeight: .infinity)
        .background(ground)
        .ignoresSafeArea()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var windows: [NSWindow] = []
    var statusItem: NSStatusItem!
    var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        ScreenSaverInstaller.shared.appDidLaunch()
        // Debug/CI: EARTHNOW_MENU_SNAPSHOT=/path.png saves an image of the menu bar panel and quits
        // (nothing else starts: no desktop window, no menu bar icon). In the app the menu material lies behind it.
        // Debug: EARTHNOW_ABOUT_SNAPSHOT=/path.png saves an image of the About window and quits
        if let out = ProcessInfo.processInfo.environment["EARTHNOW_ABOUT_SNAPSHOT"] {
            showAbout()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if let v = self.aboutWindow?.contentView,
                   let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2),
                                              pixelsHigh: Int(v.bounds.height * 2), bitsPerSample: 8,
                                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                    rep.size = v.bounds.size
                    v.cacheDisplay(in: v.bounds, to: rep)
                    _ = try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                }
                NSApp.terminate(nil)
            }
            return
        }
        if let out = ProcessInfo.processInfo.environment["EARTHNOW_MENU_SNAPSHOT"] {
            if let a = ProcessInfo.processInfo.environment["EARTHNOW_APPEARANCE"] {
                NSApp.appearance = NSAppearance(named: a == "dark" ? .darkAqua : .aqua)
            }
            MenuState.shared.opensAtLogin = true
            let v = NSHostingView(rootView: MenuPanel().background(Color(nsColor: .windowBackgroundColor)))
            v.frame = NSRect(origin: .zero, size: v.fittingSize)
            let w = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = v
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2),
                                              pixelsHigh: Int(v.bounds.height * 2), bitsPerSample: 8,
                                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                    rep.size = v.bounds.size
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                }
                NSApp.terminate(nil)
            }
            return
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "globe.europe.africa.fill", accessibilityDescription: "Earth Now")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleMenu)

        rebuildWindows()
        NotificationCenter.default.addObserver(self, selector: #selector(rebuildWindows),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Pause rendering while the screens sleep (saves battery)
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged), name: name, object: nil)
        }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)

        let env = ProcessInfo.processInfo.environment
        // Debug/screenshots: EARTHNOW_APPEARANCE=dark|light forces the appearance
        if let a = env["EARTHNOW_APPEARANCE"] { NSApp.appearance = NSAppearance(named: a == "dark" ? .darkAqua : .aqua) }
        // Debug/CI: print the loaded settings (checks that older settings are read correctly)
        if env["EARTHNOW_PRINT_CONFIG"] != nil { print("config: \(Store.shared.config.json)"); fflush(stdout) }
        if env["EARTHNOW_SETTINGS"] != nil { openSettings() }
        // Debug: EARTHNOW_SETTINGS_SCROLL=bottom scrolls the settings form to its end before the snapshot
        if env["EARTHNOW_SETTINGS_SCROLL"] == "bottom" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                func scrollViews(_ v: NSView) -> [NSScrollView] {
                    ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrollViews)
                }
                guard let content = self.settingsWindow?.contentView,
                      let sv = scrollViews(content).max(by: { $0.frame.height < $1.frame.height }),
                      let doc = sv.documentView else { return }
                let y = doc.isFlipped ? max(0, doc.frame.height - sv.contentView.bounds.height) : 0
                sv.contentView.scroll(to: NSPoint(x: 0, y: y))
                sv.reflectScrolledClipView(sv.contentView)
            }
        }
        // Debug: save an image of the settings window (including the live preview)
        if let out = env["EARTHNOW_SETTINGS_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                guard let v = self.settingsWindow?.contentView else { return }
                // Always render at 2x so screenshots are sharp even on non-Retina displays
                let size = v.bounds.size
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                                 pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
                else { return }
                rep.size = size
                v.cacheDisplay(in: v.bounds, to: rep)
                let save = { _ = try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out)) }
                // cacheDisplay leaves the live preview empty (WebGL is drawn outside AppKit),
                // so the preview's own snapshot is drawn into its place.
                func webViews(_ x: NSView) -> [WKWebView] { ((x as? WKWebView).map { [$0] } ?? []) + x.subviews.flatMap(webViews) }
                guard let web = webViews(v).first else { save(); return }
                web.takeSnapshot(with: nil) { img, _ in
                    if let img = img, let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                        var r = web.convert(web.bounds, to: v)
                        if v.isFlipped { r.origin.y = size.height - r.maxY }
                        NSGraphicsContext.saveGraphicsState()
                        NSGraphicsContext.current = ctx
                        img.draw(in: r, from: .zero, operation: .copy, fraction: 1)
                        NSGraphicsContext.restoreGraphicsState()
                    }
                    save()
                }
            }
        }
        // Debug: EARTHNOW_SNAPSHOT=/path.png saves an image of the desktop after 8 s
        if let out = env["EARTHNOW_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                (self.windows.first?.contentView as? WKWebView)?.takeSnapshot(with: nil) { img, _ in
                    guard let tiff = img?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                          let png = rep.representation(using: .png, properties: [:]) else { return }
                    try? png.write(to: URL(fileURLWithPath: out))
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc func rebuildWindows() {
        windows.forEach { $0.close() }
        windows = NSScreen.screens.map(makeWindow)
    }

    func makeWindow(for screen: NSScreen) -> NSWindow {
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.setFrame(screen.frame, display: false)
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        w.hasShadow = false
        w.contentView = EarthViews.shared.make(frame: screen.frame)
        w.orderFront(nil)
        return w
    }

    @objc func pause() { EarthViews.shared.screensAsleep = true }
    @objc func resume() { EarthViews.shared.screensAsleep = false }
    @objc func visibilityChanged() { EarthViews.shared.updatePause() }

    @objc func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "Earth Now"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView())
            w.center()
            w.setFrameAutosaveName("EarthNowSettings")
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu bar

    private lazy var menuActions = MenuActions(
        settings: { [unowned self] in openSettings() }, toggleLogin: { [unowned self] in toggleLoginItem() },
        reload: { [unowned self] in rebuildWindows() }, about: { [unowned self] in showAbout() },
        updates: { [unowned self] in checkForUpdates() }, support: { [unowned self] in openSupport() },
        quit: { NSApp.terminate(nil) })
    private lazy var menuWindow = MenuWindowController(actions: menuActions)

    @objc func toggleMenu() {
        guard let b = statusItem.button else { return }
        menuWindow.toggle(from: b)
    }

    @objc func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = L("Couldn't change the login item")
            alert.informativeText = L("Move Earth Now to your Applications folder and try again. You can also add it under System Settings › General › Login Items.")
            alert.runModal()
        }
    }

    var aboutWindow: NSWindow?

    @objc func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        if aboutWindow == nil {
            let credits = (showsPlanets
                ? L("Earth imagery: NASA Earth Observatory. Live clouds: matteason/live-cloud-maps, contains modified EUMETSAT data. Planet and Moon textures: Solar System Scope (CC BY 4.0). Pluto: NASA/Johns Hopkins University Applied Physics Laboratory/Southwest Research Institute. Sun: NASA/SDO and the AIA, EVE and HMI science teams. ISS model: NASA. 3D: three.js (MIT).")
                : L("Earth imagery: NASA Earth Observatory. Live clouds: matteason/live-cloud-maps, contains modified EUMETSAT data. Aurora: NOAA SWPC. ISS model: NASA, orbit from CelesTrak. 3D: three.js (MIT).")) + " " + L("Stars: Yale Bright Star Catalogue. Milky Way: NASA/Goddard SVS, Gaia DR2: ESA/Gaia/DPAC. Constellations and deep-sky objects: d3-celestial (BSD 3-Clause).")
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 540),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua)   // the picture is a night view
            w.backgroundColor = NSColor(red: 0.03, green: 0.035, blue: 0.05, alpha: 1)
            let host = NSHostingView(rootView: AboutView(credits: credits))
            host.sizingOptions = []   // the window keeps its size, the view fills it
            w.contentView = host
            w.setContentSize(NSSize(width: 400, height: 540))
            w.center()
            aboutWindow = w
        }
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func checkForUpdates() {
        NSWorkspace.shared.open(URL(string: "https://github.com/Hensobo/earth-now/releases/latest")!)
    }

    /// Donations (Ko-fi). Opens the page in the browser; the app itself sends nothing.
    @objc func openSupport() {
        NSWorkspace.shared.open(URL(string: "https://ko-fi.com/earthnow")!)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
