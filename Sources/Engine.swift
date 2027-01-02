import CoreImage
import CoreImage.CIFilterBuiltins

enum Engine {
    static func crop(_ i: CIImage, _ ratio: Double) -> CIImage {
        let e = i.extent
        var w = e.width, h = w / ratio
        if h > e.height { h = e.height; w = h * ratio }
        w = floor(w / 2) * 2; h = floor(h / 2) * 2
        let r = CGRect(x: floor(e.midX - w / 2), y: floor(e.midY - h / 2), width: w, height: h)
        return i.cropped(to: r).transformed(by: .init(translationX: -r.minX, y: -r.minY))
    }

    static func render(_ input: CIImage, cam: Cam, reel: Reel, ratio: Double, stamp: Bool, scene: Ambience) -> CIImage {
        var img = crop(input, ratio)
        var box = img.extent
        let s = max(box.width, box.height) / 1500
        func blur(_ i: CIImage, _ r: Double) -> CIImage {
            i.clampedToExtent().applyingGaussianBlur(sigma: r).cropped(to: box)
        }
        let lab = (cam.kind == .super8 || cam.kind == .cine) ? LabStock.all[reel.name] : nil
        if let st = lab {
            let v = st.v
            let p = PixelParams(bw: v[0], k: v[1], sat: st.lut == "Ektachrome_100D" ? 0.68 : st.lut == nil ? 0.9 : 0.8, warm: v[3], lift: v[4], grain: v[5] * Float(1 + 0.5 * scene.dim),
                size: v[6], hal: v[7], soft: v[8], wr: v[9], wg: v[10], wb: v[11], frame: 0,
                lens: cam.kind == .cine ? 0.8 : 0.3, cross: v[12])
            img = Pixel.shared.run(img, p, lut: st.lut)
            box = img.extent
        } else {
        if cam.lines > 0 && max(box.width, box.height) > cam.lines {
            let k = cam.lines / max(box.width, box.height)
            img = img.transformed(by: .init(scaleX: k, y: k)).transformed(by: .init(scaleX: 1 / k, y: 1 / k)).cropped(to: box)
        }
        if cam.soft > 0 { img = blur(img, cam.soft * s) }
        let film = cam.kind == .film || cam.kind == .super8 || cam.kind == .cine
        let dim = scene.dim
        if film && !reel.mono && reel.warm > -0.2 && scene.cast > 0 {
            let c = scene.cast
            img = img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1 + 0.14 * c, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1 + 0.02 * c, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1 - 0.18 * c, w: 0)])
        }
        if film && dim > 0 {
            img = img.applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: 9 * s, kCIInputIntensityKey: 0.18 * dim]).cropped(to: box)
            img = img.applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": CIVector(x: 0.025 * dim, y: 1 - 0.04 * dim, z: 0, w: 0),
                "inputGreenCoefficients": CIVector(x: 0.04 * dim, y: 1 - 0.05 * dim, z: 0, w: 0),
                "inputBlueCoefficients": CIVector(x: 0.025 * dim, y: 1 - 0.07 * dim, z: 0, w: 0)])
            img = blur(img, 0.6 * dim * s)
        }
        if scene.leak {
            let g = CIFilter.radialGradient()
            g.center = CGPoint(x: 0, y: box.height * .random(in: 0.2...0.8)); g.radius0 = 0; g.radius1 = Float(box.width * 0.55)
            g.color0 = CIColor(red: 0.9, green: 0.3, blue: 0.05); g.color1 = .black
            img = g.outputImage!.cropped(to: box).applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        }
        if reel.halo > 0 {
            let k = CIFilter.colorMatrix() // keep only highlights
            k.inputImage = img
            k.rVector = CIVector(x: 0.6, y: 1.8, z: 0.2, w: 0)
            k.gVector = .init(x: 0, y: 0, z: 0, w: 0); k.bVector = .init(x: 0, y: 0, z: 0, w: 0)
            k.biasVector = CIVector(x: -1.9, y: 0, z: 0, w: 0)
            let glow = blur(k.outputImage!.applyingFilter("CIColorClamp"), 10 * s)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: reel.halo * 0.5, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: reel.halo * 0.22, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0)])
            img = glow.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        }
        img = img.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: reel.mono ? 0 : reel.sat])
        let w = reel.warm * 0.08, t = reel.tint * 0.3
        img = img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1 + w, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1 - t * 0.5, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1 - w, w: 0)])
        let c = (reel.con - 1) * 0.5, l = reel.lift
        let curve = CIFilter.toneCurve()
        curve.inputImage = img
        curve.point0 = CGPoint(x: 0, y: l)
        curve.point1 = CGPoint(x: 0.25, y: 0.25 - c * 0.25 + l * 0.5)
        curve.point2 = CGPoint(x: 0.5, y: 0.5)
        curve.point3 = CGPoint(x: 0.75, y: 0.74 + c * 0.15)
        curve.point4 = CGPoint(x: 1, y: 0.94)
        img = curve.outputImage!
        if let k = stock[reel.name] { // each row sums to 1, so greys stay neutral
            img = img.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1 - k[0] - k[1], y: k[0], z: k[1], w: 0),
                "inputGVector": CIVector(x: k[2], y: 1 - k[2] - k[3], z: k[3], w: 0),
                "inputBVector": CIVector(x: k[4], y: k[5], z: 1 - k[4] - k[5], w: 0)])
        }
        if let full = tones[reel.name] {
            let t = full.enumerated().map { i, v in i >= 3 && i < 6 && v > 0 ? v * 0.15 : v * 0.65 } // shadow colour, highlight colour, hue: each reel's signature
            func poly(_ s: Double, _ h: Double) -> CIVector { CIVector(x: s, y: 1 - 2 * s, z: s + h, w: 0) }
            img = img.applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": poly(t[0], t[3]),
                "inputGreenCoefficients": poly(t[1], t[4]),
                "inputBlueCoefficients": poly(t[2], t[5])])
                .applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: t[6]])
        }
        if cam.kind == .ccd || cam.kind == .camcorder {
            img = img.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.7, kCIInputRadiusKey: 1.8 * s])
        }
        if cam.kind == .camcorder { // tape records colour softly and slightly late
            let tapeCam = cam.name == "Tape Handycam"
            let colour = blur(img, (tapeCam ? 7 : 3) * s).transformed(by: .init(translationX: (tapeCam ? 7 : 2) * s, y: 0)).clampedToExtent().cropped(to: box)
            img = colour.applyingFilter("CIColorBlendMode", parameters: [kCIInputBackgroundImageKey: img])
            img = img.applyingFilter("CIHighlightShadowAdjust", parameters: ["inputHighlightAmount": 1.0, "inputShadowAmount": tapeCam ? 0.1 : 0.3])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: tapeCam ? 0.22 : 0.08])
            let lines = CIFilter.stripesGenerator()
            lines.color0 = .white
            lines.color1 = tapeCam ? CIColor(red: 0.84, green: 0.84, blue: 0.84) : CIColor(red: 0.94, green: 0.94, blue: 0.94)
            lines.width = Float(max(2, 2.5 * s))
            img = lines.outputImage!.transformed(by: .init(rotationAngle: .pi / 2)).cropped(to: box)
                .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        }
        if cam.kind == .super8 { // gate weave and exposure flicker
            img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: Double.random(in: -0.08...0.08)])
                .clampedToExtent()
                .transformed(by: .init(translationX: .random(in: -2...2) * s, y: .random(in: -3...3) * s))
        }
        if cam.name == "Tape Handycam" { // wandering tracking band
            let y = CGFloat.random(in: 0...box.height * 0.9)
            let band = img.cropped(to: CGRect(x: 0, y: y, width: box.width, height: 14 * s))
                .transformed(by: .init(translationX: .random(in: -18...18) * s, y: 0))
            img = band.composited(over: img)
        }
        let digital = cam.kind == .ccd || cam.kind == .sim || cam.kind == .camcorder
        let freq = digital ? Double(min(box.width, box.height)) / 2 : 900 - reel.grain * 450
        let finish = PixelParams(bw: 2, k: 0, sat: digital ? 1 : 0.92, warm: 0,
            lift: Float(digital ? 0.035 + 0.08 * scene.dim : 0.012),
            grain: Float(reel.grain * (digital ? 0.04 : 0.11) * (1 + 0.8 * scene.dim)), size: Float(freq),
            hal: cam.kind == .sim ? 0.001 : digital ? 0.004 : Float(cam.soft * 0.0025),
            soft: cam.name == "Tape Handycam" ? 0.004 : cam.kind == .camcorder ? 0.0012 : 0,
            wr: 0, wg: 0, wb: 0, frame: 0, lens: 0, cross: digital ? 0.82 : 0.45)
        img = Pixel.shared.run(img.cropped(to: box), finish, lut: nil)
        }
        if scene.night && cam.kind == .camcorder { // infrared-style night shot
            img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 1.8])
                .applyingFilter("CIPhotoEffectMono")
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.3, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0.35, w: 0)])
            let n = CIFilter.randomGenerator().outputImage!.transformed(by: .init(translationX: -.random(in: 0...900), y: -.random(in: 0...900)))
                .transformed(by: .init(scaleX: 2 * s, y: 2 * s)).applyingFilter("CIPhotoEffectMono")
                .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0.16)])
            img = n.cropped(to: box).composited(over: img).applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 2, kCIInputRadiusKey: 1.6])
        }
        if stamp {
            let now = Date()
            func d(_ f: String) -> String { let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; return x.string(from: now) }
            let (words, font, size, r, g, b, left): (String, String, Double, Double, Double, Double, Bool)
            switch cam.kind {
            case .film: (words, font, size, r, g, b, left) = (d("''yy  M  d"), "Courier-Bold", 46, 1, 0.5, 0.08, false)
            case .ccd: (words, font, size, r, g, b, left) = (d("yyyy/MM/dd"), "Menlo-Bold", 40, 1, 0.75, 0.15, false)
            case .sim: (words, font, size, r, g, b, left) = (d("yyyy.MM.dd  HH:mm"), "HelveticaNeue", 32, 1, 1, 1, false)
            case .camcorder: (words, font, size, r, g, b, left) = (d("h:mm a\nMMM. d yyyy").uppercased(), "Courier-Bold", 50, 0.95, 0.95, 0.95, true)
            case .super8, .cine: (words, font, size, r, g, b, left) = (d("MMMM yyyy"), "Georgia-Italic", 44, 0.96, 0.9, 0.72, true)
            }
            let t = CIFilter.textImageGenerator()
            t.text = words; t.fontName = font; t.fontSize = Float(size * s)
            let ink = t.outputImage!.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: r, y: g, z: b, w: 0)])
            img = ink.transformed(by: .init(translationX: left ? 60 * s : box.width - ink.extent.width - 60 * s, y: 60 * s)).composited(over: img)
        }
        return img.cropped(to: box)
    }
}

private let tones: [String: [Double]] = [
    "Cool Daylight": [-0.01, 0.02, 0.06, -0.03, 0.01, 0.03, 0.00],
    "Faded VHS": [0.08, 0.04, 0.10, -0.02, 0.00, -0.04, 0.04],
    "Warm Indoor": [0.04, 0.02, 0.00, 0.04, 0.01, -0.05, -0.02],
    "Tape Standard": [0.00, 0.01, 0.03, 0.00, 0.00, -0.01, 0.00],
    "Crisp Cool": [-0.02, 0.00, 0.03, -0.02, 0.00, 0.03, 0.00],
    "Warm Skin": [0.02, 0.01, 0.00, 0.05, 0.02, -0.04, 0.00],
    "Vivid Pop": [-0.02, -0.02, 0.00, 0.03, 0.00, 0.00, 0.00],
    "Natural": [0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00],
    "Kodak Gold 200": [0.03, 0.01, -0.03, 0.07, 0.03, -0.09, 0.00],
    "Kodak UltraMax 400": [0.02, 0.04, 0.02, 0.03, 0.00, -0.04, 0.03],
    "Kodak Portra 160": [0.02, 0.02, 0.04, 0.04, 0.01, -0.01, 0.00],
    "Kodak Portra 800": [0.05, 0.01, 0.03, 0.05, 0.01, -0.05, -0.03],
    "Kodak Ektar 100": [-0.02, -0.02, 0.02, 0.03, -0.01, 0.02, -0.05],
    "Fuji Superia 400": [-0.02, 0.05, 0.02, -0.03, 0.04, -0.02, 0.08],
    "CineStill 800T": [-0.03, 0.03, 0.10, 0.06, -0.01, -0.02, 0.00],
    "CineStill 400D": [0.00, 0.04, 0.06, 0.05, 0.02, -0.05, 0.00],
    "Fuji Velvia 50": [-0.03, -0.02, 0.05, 0.01, 0.00, 0.04, 0.00],
    "Fuji Provia 100F": [-0.02, 0.00, 0.03, -0.03, 0.02, 0.05, 0.04],
    "Kodachrome 64": [0.07, -0.02, -0.04, 0.06, 0.00, -0.05, -0.07],
    "Expired ColorPlus": [0.10, 0.01, 0.09, 0.02, 0.05, -0.10, 0.10],
    "Kodachrome 40": [0.06, 0.00, -0.04, 0.06, 0.02, -0.08, -0.04],
    "Vision3 50D S8": [0.01, 0.03, 0.05, 0.05, 0.02, -0.04, 0.00],
    "Vision3 200T S8": [-0.02, 0.05, 0.08, 0.06, 0.00, -0.06, 0.00],
    "Vision3 500T S8": [0.00, 0.08, 0.09, 0.08, -0.02, -0.04, 0.05],
    "Faded Ektachrome": [0.13, 0.06, 0.03, 0.03, 0.01, -0.12, 0.06],
    "Vision3 50D": [-0.01, 0.02, 0.04, 0.04, 0.01, -0.03, 0.00],
    "Vision3 250D": [-0.04, 0.03, 0.06, 0.07, 0.01, -0.06, 0.00],
    "Vision3 500T": [-0.05, 0.02, 0.12, 0.08, -0.02, -0.05, 0.00],
    "Standard Slide": [0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00],
    "Velvet": [-0.02, -0.03, 0.04, 0.04, -0.02, 0.03, -0.06],
    "Soft Portrait": [0.05, 0.03, 0.03, 0.04, 0.00, -0.02, 0.00],
    "Classic Chrome-ish": [-0.02, 0.03, 0.04, 0.02, 0.00, -0.07, 0.06],
    "Nostalgic Neg": [0.02, 0.00, 0.02, 0.11, 0.04, -0.10, -0.03],
    "Cinema Soft": [0.03, 0.07, 0.08, -0.01, 0.02, 0.01, 0.00],
    "Bleach": [-0.04, -0.01, 0.02, 0.02, 0.03, 0.01, 0.00],
    "Auto Color": [0.00, 0.00, 0.02, 0.00, 0.00, 0.02, 0.00],
    "Vivid": [-0.02, -0.02, 0.03, 0.06, 0.00, 0.04, -0.05],
    "Cool": [-0.03, 0.03, 0.10, -0.06, 0.02, 0.08, 0.00],
    "Sepia Night": [0.08, 0.03, -0.04, 0.08, 0.03, -0.08, 0.00],
    "Kodak Tri-X 400": [0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00],
    "Ilford Delta 3200": [0.08, 0.08, 0.08, -0.02, -0.02, -0.02, 0.00],
    "Kodak T-Max 100": [0.02, 0.01, -0.02, 0.03, 0.02, -0.02, 0.00],
    "Tri-X Reversal": [-0.04, -0.04, -0.04, 0.04, 0.04, 0.04, 0.00],
    "Eastman Double-X": [-0.01, 0.01, 0.04, -0.01, 0.00, 0.03, 0.00],
    "Mono Acros-ish": [-0.02, -0.02, -0.02, 0.02, 0.02, 0.02, 0.00]
]

struct Ambience { var dim = 0.0, cast = 0.0, night = false, leak = false }

// r<-g, r<-b, g<-r, g<-b, b<-r, b<-g
private let stock: [String: [Double]] = [
    "Kodak Gold 200": [-0.05, -0.04, 0.02, -0.01, 0.01, 0.07],
    "Kodak UltraMax 400": [-0.10, -0.01, -0.03, 0.02, 0.0, 0.03],
    "Kodak Portra 160": [0.04, -0.02, 0.03, 0.01, 0.01, 0.04],
    "Kodak Portra 800": [0.02, -0.04, 0.05, -0.01, 0.0, 0.07],
    "Kodak Ektar 100": [-0.14, -0.02, -0.05, -0.04, -0.02, -0.08],
    "Fuji Superia 400": [0.03, -0.01, -0.09, -0.02, -0.03, 0.08],
    "CineStill 800T": [0.01, 0.0, -0.03, 0.07, -0.02, 0.03],
    "CineStill 400D": [0.02, -0.03, 0.01, 0.03, -0.01, 0.05],
    "Fuji Velvia 50": [-0.12, -0.05, -0.10, -0.04, 0.02, -0.12],
    "Fuji Provia 100F": [-0.05, -0.01, -0.03, -0.02, -0.02, -0.03],
    "Kodachrome 64": [-0.14, 0.01, 0.04, -0.06, 0.03, -0.09]
]
