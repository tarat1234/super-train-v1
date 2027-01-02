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
        case .sim: return "Modern digicams"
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
        R("Kodak Gold 200", 1.05, 1.08, 0.35, 0.02, 0.03, 0.35, 0.25), R("Kodak UltraMax 400", 0.96, 0.96, 0.15, 0.0, 0.05, 0.40, 0.20),
        R("Kodak Portra 160", 0.92, 0.93, 0.12, 0.02, 0.05, 0.18, 0.12), R("Kodak Portra 800", 0.98, 0.98, 0.18, 0.02, 0.05, 0.60, 0.30),
        R("Kodak Ektar 100", 1.15, 1.22, 0.05, 0.03, 0.0, 0.15, 0.10), R("Fuji Superia 400", 1.04, 1.05, -0.08, -0.06, 0.03, 0.42, 0.18),
        R("CineStill 800T", 1.02, 1.0, -0.55, 0.02, 0.04, 0.60, 1.0), R("CineStill 400D", 0.95, 0.95, 0.05, -0.01, 0.05, 0.38, 0.35),
        R("Fuji Velvia 50", 1.22, 1.30, -0.05, 0.04, 0.0, 0.10, 0.05), R("Fuji Provia 100F", 1.16, 1.10, -0.10, 0.0, 0.0, 0.14, 0.05),
        R("Kodachrome 64", 1.14, 1.04, 0.22, 0.05, 0.0, 0.16, 0.08), R("Expired ColorPlus", 0.86, 0.82, 0.25, 0.12, 0.10, 0.75, 0.30),
        R("Kodak Tri-X 400", 1.10, 0, 0, 0, 0.03, 0.55, 0.15, mono: true), R("Ilford Delta 3200", 1.20, 0, 0, 0, 0.05, 1.0, 0.25, mono: true),
        R("Kodak T-Max 100", 1.08, 0, 0, 0, 0.02, 0.20, 0.08, mono: true)
    ]
    static let motionReels = [
        R("Kodachrome 40", 1.16, 1.15, 0.30, 0.04, 0.02, 0.65, 0.25), R("Vision3 50D S8", 0.98, 1.0, 0.08, 0.0, 0.05, 0.55, 0.30),
        R("Vision3 200T S8", 1.0, 0.98, -0.20, 0.0, 0.05, 0.75, 0.60), R("Vision3 500T S8", 0.97, 0.95, -0.35, 0.02, 0.07, 0.95, 0.80),
        R("Tri-X Reversal", 1.22, 0, 0, 0, 0.02, 0.85, 0.20, mono: true), R("Ektachrome 100D", 1.2, 1.15, -0.03, 0, 0.01, 0.6, 0.15), R("Faded Ektachrome", 0.84, 0.78, 0.40, 0.08, 0.12, 0.80, 0.35),
        R("Vision3 50D", 0.96, 1.02, 0.06, 0.0, 0.04, 0.18, 0.30), R("Vision3 250D", 0.96, 0.98, 0.04, 0.0, 0.04, 0.30, 0.35),
        R("Vision3 500T", 0.98, 0.96, -0.30, 0.01, 0.05, 0.50, 0.75), R("Eastman Double-X", 1.12, 0, 0, 0, 0.03, 0.45, 0.20, mono: true)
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
        Cam(name: "Pocket Zoom FZ", kind: .sim, ratios: [3.0/4, 9.0/16, 1], manual: false, flash: true, soft: 0.3, vignette: 0.3, lines: 3000),
        Cam(name: "Vlog Compact G7", kind: .sim, ratios: [3.0/4, 2.0/3, 9.0/16, 1], manual: true, flash: true, soft: 0, vignette: 0.15, lines: 0),
        Cam(name: "Home Movie S8", kind: .super8, ratios: [3.0/4], manual: false, flash: false, soft: 1.6, vignette: 1.2, lines: 960, fps: 18),
        Cam(name: "Director S8", kind: .super8, ratios: [3.0/4, 9.0/16], manual: true, flash: false, soft: 0.9, vignette: 0.7, lines: 1200, fps: 24),
        Cam(name: "Studio 35 Cine", kind: .cine, ratios: [9.0/16, 1.0/2.39], manual: true, flash: false, soft: 0.3, vignette: 0.3, lines: 0, fps: 24),
        Cam(name: "Tape Handycam", kind: .camcorder, ratios: [3.0/4], manual: false, flash: false, soft: 1.2, vignette: 0.3, lines: 640),
        Cam(name: "MiniDV", kind: .camcorder, ratios: [3.0/4, 9.0/16], manual: true, flash: false, soft: 0.4, vignette: 0.2, lines: 720)
    ]
    static func reels(for cam: Cam) -> [Reel] {
        let packs = (try? FileManager.default.contentsOfDirectory(at: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0], includingPropertiesForKeys: nil)) ?? []
        let extra = packs.filter { $0.pathExtension == "json" }.compactMap { try? JSONDecoder().decode(Reel.self, from: Data(contentsOf: $0)) }
        switch cam.kind {
        case .film: return stillReels + extra
        case .super8: return Array(motionReels.prefix(7)) + extra
        case .cine: return Array(motionReels.dropFirst(7)) + extra
        case .sim: return modern
        case .ccd: return digital
        case .camcorder: return tape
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
        case "Pocket Zoom FZ": return [28, 140]
        case "Vlog Compact G7": return [24, 100]
        default: return [13, 24, 48, 77]
        }
    }
    static func zooms(_ c: Cam) -> Bool { c.kind == .ccd || c.kind == .sim || c.kind == .super8 || c.kind == .camcorder }
    static func defaultLens(_ c: Cam) -> Double { c.kind == .sim || c.kind == .cine || c.name == "Student SLR" ? 24 : lenses(c)[0] }
}

extension Catalog {
    static let modern = [R("Natural", 1.02, 1.04, 0.05, 0, 0.0, 0.04, 0), R("Vivid Pop", 1.10, 1.22, 0.05, 0.01, 0, 0.05, 0),
        R("Warm Skin", 0.96, 1.02, 0.22, 0.02, 0.02, 0.04, 0), R("Crisp Cool", 1.08, 1.06, -0.12, 0, 0, 0.04, 0)]
    static let era = ["Sunny Disposable": "1990s", "Pocket Point & Shoot": "1990s", "Brass Rangefinder": "1950s", "Student SLR": "1970s",
        "Plastic Toy 120": "1980s", "Silver Slim 5MP": "2005", "Party Pink 3MP": "2003", "Prosumer 8MP": "2006", "Pocket Zoom FZ": "2020s",
        "Vlog Compact G7": "2019", "Home Movie S8": "1960s", "Director S8": "1970s", "Studio 35 Cine": "Cinema", "Tape Handycam": "1990s", "MiniDV": "2000s"]
    static let hint = ["Kodak Gold 200": "Sunny days, golden hour", "Kodak UltraMax 400": "All-round: parties, streets", "Kodak Portra 160": "Skin in soft daylight",
        "Kodak Portra 800": "Indoors, evenings, people", "Kodak Ektar 100": "Bright landscapes, bold colour", "Fuji Superia 400": "Greenery, overcast days",
        "CineStill 800T": "Night signs and lamps", "CineStill 400D": "Mixed daylight, dusk", "Fuji Velvia 50": "Sunsets, scenery", "Fuji Provia 100F": "Clean daylight",
        "Kodachrome 64": "Summer travel, reds", "Expired ColorPlus": "Nostalgia, flat light", "Kodak Tri-X 400": "Street, documentary", "Ilford Delta 3200": "Very dark rooms",
        "Kodak T-Max 100": "Fine detail in daylight", "Kodachrome 40": "Home movies in sun", "Vision3 500T S8": "Indoor lamps, night", "Vision3 500T": "Night interiors"]
}

extension Catalog {
    static let tape = [R("Tape Standard", 1.04, 0.90, 0.02, -0.02, 0.05, 0.22, 0), R("Warm Indoor", 0.98, 0.95, 0.40, 0.03, 0.06, 0.30, 0),
        R("Faded VHS", 0.86, 0.72, 0.10, 0.05, 0.12, 0.40, 0), R("Cool Daylight", 1.10, 1.05, -0.28, -0.02, 0.03, 0.20, 0)]
}
