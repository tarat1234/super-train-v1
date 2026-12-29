import Foundation

struct Reel: Codable, Identifiable, Hashable {
    var name: String
    var con, sat, warm, tint, lift, grain, halo: Double
    var mono = false
    var id: String { name }
}

struct Cam: Identifiable, Hashable {
    enum Kind { case film, ccd, sim, super8, cine, camcorder }
    let name: String, kind: Kind
    let ratios: [Double] // portrait width / height
    let manual: Bool, flash: Bool
    let soft: Double, vignette: Double, lines: Double // lines = long-edge resolution, 0 = full
    var fps: Int32 = 30
    var id: String { name }
    var isVideo: Bool { kind == .super8 || kind == .cine || kind == .camcorder }
    var shelf: String {
        switch kind {
        case .film: return "Film cameras"
        case .ccd: return "CCD digicams"
        case .sim: return "Modern sims"
        case .super8: return "Super 8"
        case .cine: return "Film cine"
        case .camcorder: return "Camcorders"
        }
    }
}

private func R(_ n: String, _ c: Double, _ s: Double, _ w: Double, _ t: Double, _ l: Double, _ g: Double, _ h: Double, mono: Bool = false) -> Reel {
    Reel(name: n, con: c, sat: s, warm: w, tint: t, lift: l, grain: g, halo: h, mono: mono)
}

enum Catalog {
    static let stillReels = [
        R("Gold Hour 200", 1.05, 1.08, 0.35, 0.02, 0.03, 0.35, 0.25), R("Porch 400", 0.96, 0.96, 0.15, 0.0, 0.05, 0.40, 0.20),
        R("Portrait 160", 0.92, 0.93, 0.12, 0.02, 0.05, 0.18, 0.12), R("Portrait 800", 0.98, 0.98, 0.18, 0.02, 0.05, 0.60, 0.30),
        R("Vivid 100", 1.15, 1.22, 0.05, 0.03, 0.0, 0.15, 0.10), R("Meadow 400", 1.04, 1.05, -0.08, -0.06, 0.03, 0.42, 0.18),
        R("Night Tungsten 800", 1.02, 1.0, -0.55, 0.02, 0.04, 0.60, 1.0), R("Daylight Cine 250", 0.95, 0.95, 0.05, -0.01, 0.05, 0.38, 0.35),
        R("Slide 50", 1.22, 1.30, -0.05, 0.04, 0.0, 0.10, 0.05), R("Slide 100", 1.16, 1.10, -0.10, 0.0, 0.0, 0.14, 0.05),
        R("Red Archive 64", 1.14, 1.04, 0.22, 0.05, 0.0, 0.16, 0.08), R("Expired 200", 0.86, 0.82, 0.25, 0.12, 0.10, 0.75, 0.30),
        R("Silver 400", 1.10, 0, 0, 0, 0.03, 0.55, 0.15, mono: true), R("Silver 3200", 1.20, 0, 0, 0, 0.05, 1.0, 0.25, mono: true),
        R("Fine Silver 100", 1.08, 0, 0, 0, 0.02, 0.20, 0.08, mono: true)
    ]
    static let motionReels = [
        R("S8 Chrome 40", 1.16, 1.15, 0.30, 0.04, 0.02, 0.65, 0.25), R("S8 Vision 50D", 0.98, 1.0, 0.08, 0.0, 0.05, 0.55, 0.30),
        R("S8 Vision 200T", 1.0, 0.98, -0.20, 0.0, 0.05, 0.75, 0.60), R("S8 Vision 500T", 0.97, 0.95, -0.35, 0.02, 0.07, 0.95, 0.80),
        R("S8 Silver Reversal", 1.22, 0, 0, 0, 0.02, 0.85, 0.20, mono: true), R("S8 Home Faded", 0.84, 0.78, 0.40, 0.08, 0.12, 0.80, 0.35),
        R("Cine 50D", 0.96, 1.02, 0.06, 0.0, 0.04, 0.18, 0.30), R("Cine 250D", 0.96, 0.98, 0.04, 0.0, 0.04, 0.30, 0.35),
        R("Cine 500T", 0.98, 0.96, -0.30, 0.01, 0.05, 0.50, 0.75), R("Cine Silver", 1.12, 0, 0, 0, 0.03, 0.45, 0.20, mono: true)
    ]
    static let simLooks = [
        R("Standard Slide", 1.08, 1.05, 0.02, 0.0, 0.0, 0, 0), R("Velvet", 1.18, 1.32, 0.04, 0.04, 0.0, 0, 0),
        R("Soft Portrait", 0.92, 0.94, 0.08, 0.02, 0.04, 0, 0), R("Classic Chrome-ish", 1.08, 0.78, -0.08, -0.02, 0.02, 0.08, 0),
        R("Nostalgic Neg", 1.06, 1.0, 0.30, 0.03, 0.03, 0.15, 0), R("Cinema Soft", 0.84, 0.72, 0.0, -0.02, 0.07, 0.08, 0),
        R("Bleach", 1.30, 0.55, -0.04, 0.0, 0.0, 0.20, 0), R("Mono Acros-ish", 1.12, 0, 0, 0, 0.0, 0.15, 0, mono: true)
    ]
    static let digital = [
        R("Auto Color", 1.10, 1.15, 0.0, 0.02, 0.02, 0.18, 0), R("Vivid", 1.18, 1.35, 0.05, 0.02, 0.0, 0.18, 0),
        R("Cool", 1.08, 1.05, -0.30, 0.0, 0.02, 0.18, 0), R("Sepia Night", 1.0, 0.35, 0.60, 0.0, 0.04, 0.30, 0)
    ]
    static let cams: [Cam] = [
        Cam(name: "Sunny Disposable", kind: .film, ratios: [2.0/3], manual: false, flash: true, soft: 1.4, vignette: 1.0, lines: 0),
        Cam(name: "Pocket Point & Shoot", kind: .film, ratios: [2.0/3], manual: false, flash: true, soft: 0.8, vignette: 0.6, lines: 0),
        Cam(name: "Brass Rangefinder", kind: .film, ratios: [2.0/3], manual: true, flash: false, soft: 0.4, vignette: 0.5, lines: 0),
        Cam(name: "Student SLR", kind: .film, ratios: [2.0/3], manual: true, flash: true, soft: 0.3, vignette: 0.3, lines: 0),
        Cam(name: "Plastic Toy 120", kind: .film, ratios: [1], manual: false, flash: false, soft: 2.6, vignette: 1.7, lines: 0),
        Cam(name: "Silver Slim 5MP", kind: .ccd, ratios: [3.0/4, 9.0/16], manual: false, flash: true, soft: 0, vignette: 0.3, lines: 2560),
        Cam(name: "Party Pink 3MP", kind: .ccd, ratios: [3.0/4], manual: false, flash: true, soft: 0.4, vignette: 0.4, lines: 2048),
        Cam(name: "Prosumer 8MP", kind: .ccd, ratios: [3.0/4, 2.0/3], manual: true, flash: true, soft: 0, vignette: 0.2, lines: 3264),
        Cam(name: "Retro Mirrorless", kind: .sim, ratios: [2.0/3, 3.0/4, 1, 9.0/16], manual: true, flash: true, soft: 0, vignette: 0.15, lines: 0),
        Cam(name: "Home Movie S8", kind: .super8, ratios: [3.0/4], manual: false, flash: false, soft: 1.6, vignette: 1.2, lines: 960, fps: 18),
        Cam(name: "Director S8", kind: .super8, ratios: [3.0/4, 9.0/16], manual: true, flash: false, soft: 0.9, vignette: 0.7, lines: 1200, fps: 24),
        Cam(name: "Studio 35 Cine", kind: .cine, ratios: [9.0/16, 1.0/2.39], manual: true, flash: false, soft: 0.3, vignette: 0.3, lines: 0, fps: 24),
        Cam(name: "Tape Handycam", kind: .camcorder, ratios: [3.0/4], manual: false, flash: false, soft: 1.2, vignette: 0.3, lines: 640),
        Cam(name: "MiniDV", kind: .camcorder, ratios: [3.0/4, 9.0/16], manual: true, flash: false, soft: 0.4, vignette: 0.2, lines: 720)
    ]
    static func reels(for cam: Cam) -> [Reel] {
        let packs = (try? FileManager.default.contentsOfDirectory(at: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0], includingPropertiesForKeys: nil)) ?? []
        let extra = packs.compactMap { try? JSONDecoder().decode(Reel.self, from: Data(contentsOf: $0)) }
        switch cam.kind {
        case .film: return stillReels + extra
        case .super8: return motionReels.filter { $0.name.hasPrefix("S8") } + extra
        case .cine: return motionReels.filter { $0.name.hasPrefix("Cine") } + extra
        case .sim: return simLooks + extra
        case .ccd, .camcorder: return digital
        }
    }
}

extension Catalog {
    static func lenses(_ c: Cam) -> [Double] { // 35mm-equivalent
        switch c.name {
        case "Sunny Disposable": return [32]
        case "Plastic Toy 120": return [40]
        case "Pocket Point & Shoot": return [35, 70]
        case "Brass Rangefinder": return [35, 50, 75]
        case "Silver Slim 5MP", "Party Pink 3MP": return [35, 105]
        case "Prosumer 8MP": return [28, 200]
        case "Home Movie S8": return [28, 112]
        case "Director S8": return [24, 144]
        case "Tape Handycam": return [40, 800]
        case "MiniDV": return [40, 480]
        default: return [13, 24, 48, 77]
        }
    }
    static func zooms(_ c: Cam) -> Bool { c.kind == .ccd || c.kind == .super8 || c.kind == .camcorder }
    static func defaultLens(_ c: Cam) -> Double { c.kind == .sim || c.kind == .cine || c.name == "Student SLR" ? 24 : lenses(c)[0] }
}
