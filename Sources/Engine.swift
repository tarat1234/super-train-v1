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

    static func render(_ input: CIImage, cam: Cam, reel: Reel, ratio: Double, stamp: Bool) -> CIImage {
        var img = crop(input, ratio)
        let box = img.extent
        let s = max(box.width, box.height) / 1500
        func blur(_ i: CIImage, _ r: Double) -> CIImage {
            i.clampedToExtent().applyingGaussianBlur(sigma: r).cropped(to: box)
        }
        if cam.lines > 0 && max(box.width, box.height) > cam.lines {
            let k = cam.lines / max(box.width, box.height)
            img = img.transformed(by: .init(scaleX: k, y: k)).transformed(by: .init(scaleX: 1 / k, y: 1 / k)).cropped(to: box)
        }
        if cam.soft > 0 { img = blur(img, cam.soft * s) }
        if reel.halo > 0 {
            let k = CIFilter.colorMatrix() // keep only highlights
            k.inputImage = img
            k.rVector = CIVector(x: 0.6, y: 1.8, z: 0.2, w: 0)
            k.gVector = .init(x: 0, y: 0, z: 0, w: 0); k.bVector = .init(x: 0, y: 0, z: 0, w: 0)
            k.biasVector = CIVector(x: -1.9, y: 0, z: 0, w: 0)
            let glow = blur(k.outputImage!.applyingFilter("CIColorClamp"), 10 * s)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: reel.halo * 0.8, y: 0, z: 0, w: 0),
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
        curve.point3 = CGPoint(x: 0.75, y: 0.75 + c * 0.25)
        curve.point4 = CGPoint(x: 1, y: 0.97)
        img = curve.outputImage!
        if let full = tones[reel.name] {
            let t = full.map { $0 * 0.65 } // shadow colour, highlight colour, hue: each reel's signature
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
        if cam.kind == .camcorder {
            let colour = blur(img, 5 * s) // smeared colour, sharper brightness
            img = colour.applyingFilter("CIColorBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        }
        if reel.grain > 0 {
            let a = reel.grain * 0.12
            let noise = CIFilter.randomGenerator().outputImage!
                .transformed(by: .init(translationX: -.random(in: 0...2000), y: -.random(in: 0...2000)))
                .transformed(by: .init(scaleX: max(1, 1.3 * s), y: max(1, 1.3 * s)))
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 0.5 - a / 2, y: 0.5 - a / 2, z: 0.5 - a / 2, w: 1)])
                .cropped(to: box)
            img = noise.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        }
        if cam.vignette > 0 {
            img = img.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: cam.vignette, kCIInputRadiusKey: 1.6])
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
        if stamp {
            let f = DateFormatter(); f.dateFormat = "''yy MM dd"
            let text = CIFilter.textImageGenerator()
            text.text = f.string(from: Date()); text.fontName = "Courier-Bold"; text.fontSize = Float(48 * s)
            let orange = text.outputImage!.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 1, y: 0.55, z: 0.1, w: 0)])
            img = orange.transformed(by: .init(translationX: box.width - orange.extent.width - 60 * s, y: 60 * s)).composited(over: img)
        }
        return img.cropped(to: box)
    }
}

private let tones: [String: [Double]] = [
    "Gold Hour 200": [0.03, 0.01, -0.03, 0.07, 0.03, -0.09, 0.00],
    "Porch 400": [0.02, 0.04, 0.02, 0.03, 0.00, -0.04, 0.03],
    "Portrait 160": [0.02, 0.02, 0.04, 0.04, 0.01, -0.01, 0.00],
    "Portrait 800": [0.05, 0.01, 0.03, 0.05, 0.01, -0.05, -0.03],
    "Vivid 100": [-0.02, -0.02, 0.02, 0.03, -0.01, 0.02, -0.05],
    "Meadow 400": [-0.02, 0.05, 0.02, -0.03, 0.04, -0.02, 0.08],
    "Night Tungsten 800": [-0.03, 0.03, 0.10, 0.06, -0.01, -0.02, 0.00],
    "Daylight Cine 250": [0.00, 0.04, 0.06, 0.05, 0.02, -0.05, 0.00],
    "Slide 50": [-0.03, -0.02, 0.05, 0.01, 0.00, 0.04, 0.00],
    "Slide 100": [-0.02, 0.00, 0.03, -0.03, 0.02, 0.05, 0.04],
    "Red Archive 64": [0.07, -0.02, -0.04, 0.06, 0.00, -0.05, -0.07],
    "Expired 200": [0.10, 0.01, 0.09, 0.02, 0.05, -0.10, 0.10],
    "S8 Chrome 40": [0.06, 0.00, -0.04, 0.06, 0.02, -0.08, -0.04],
    "S8 Vision 50D": [0.01, 0.03, 0.05, 0.05, 0.02, -0.04, 0.00],
    "S8 Vision 200T": [-0.02, 0.05, 0.08, 0.06, 0.00, -0.06, 0.00],
    "S8 Vision 500T": [0.00, 0.08, 0.09, 0.08, -0.02, -0.04, 0.05],
    "S8 Home Faded": [0.13, 0.06, 0.03, 0.03, 0.01, -0.12, 0.06],
    "Cine 50D": [-0.01, 0.02, 0.04, 0.04, 0.01, -0.03, 0.00],
    "Cine 250D": [-0.04, 0.03, 0.06, 0.07, 0.01, -0.06, 0.00],
    "Cine 500T": [-0.05, 0.02, 0.12, 0.08, -0.02, -0.05, 0.00],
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
    "Silver 400": [0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00],
    "Silver 3200": [0.08, 0.08, 0.08, -0.02, -0.02, -0.02, 0.00],
    "Fine Silver 100": [0.02, 0.01, -0.02, 0.03, 0.02, -0.02, 0.00],
    "S8 Silver Reversal": [-0.04, -0.04, -0.04, 0.04, 0.04, 0.04, 0.00],
    "Cine Silver": [-0.01, 0.01, 0.04, -0.01, 0.00, 0.03, 0.00],
    "Mono Acros-ish": [-0.02, -0.02, -0.02, 0.02, 0.02, 0.02, 0.00]
]
