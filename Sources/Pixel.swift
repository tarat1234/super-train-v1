import CoreImage
import Metal

struct PixelParams { var bw, k, sat, warm, lift, grain, size, hal, soft, wr, wg, wb, frame, lens, cross: Float }

// Film stocks that run the full per-pixel pipeline.
struct LabStock {
    let lut: String?, kelvin: Float, v: [Float] // bw, contrast, sat, warm, lift, grain, size, halation, soft, wr, wg, wb, cross
    static let all: [String: LabStock] = [
        "Vision3 50D": .init(lut: "Vision3_50D", kelvin: 5500, v: [0,1.05,1.05,0.05,0.006,0.035,620,0.15,0.0011,0,0,0,0.03]),
        "Vision3 50D S8": .init(lut: "Vision3_50D", kelvin: 5500, v: [0,1.05,1.05,0.05,0.006,0.06,430,0.18,0.0018,0,0,0,0.03]),
        "Vision3 250D": .init(lut: "Vision3_50D", kelvin: 5500, v: [0,1,1,0,0.008,0.055,520,0.18,0.0012,0,0,0,0]),
        "Vision3 500T": .init(lut: "Vision3_500T", kelvin: 3200, v: [0,0.98,0.98,0.02,0.010,0.080,430,0.22,0.0015,0,0,0,-0.04]),
        "Vision3 500T S8": .init(lut: "Vision3_500T", kelvin: 3200, v: [0,0.98,0.98,0.02,0.012,0.11,320,0.28,0.0022,0,0,0,-0.04]),
        "Vision3 200T S8": .init(lut: "Vision3_500T", kelvin: 3200, v: [0,0.98,1,0,0.008,0.08,390,0.24,0.002,0,0,0,0]),
        "Ektachrome 100D": .init(lut: "Ektachrome_100D", kelvin: 5500, v: [0,1.5,1.2,-0.03,0.002,0.065,420,0.14,0.0017,0,0,0,0.02]),
        "Tri-X Reversal": .init(lut: nil, kelvin: 5500, v: [1,1.4,1,0,0.004,0.11,340,0.2,0.0018,0.25,0.40,0.35,0]),
        "Eastman Double-X": .init(lut: nil, kelvin: 5500, v: [1,1.22,1,0,0.008,0.06,500,0.3,0.0013,0.22,0.43,0.35,0])
    ]
}

final class Pixel {
    static let shared = Pixel()
    private let device = MTLCreateSystemDefaultDevice()!
    private lazy var queue = device.makeCommandQueue()!
    private lazy var pipeline = try! device.makeComputePipelineState(function: device.makeDefaultLibrary()!.makeFunction(name: "film")!)
    private lazy var ci = CIContext(mtlDevice: device, options: [.workingFormat: CIFormat.RGBAh])
    private var luts: [String: MTLTexture] = [:]
    private var input: MTLTexture?
    private var frame = 0

    private func texture(_ w: Int, _ h: Int) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        d.usage = [.shaderRead, .shaderWrite, .renderTarget]
        return device.makeTexture(descriptor: d)!
    }

    private func lut(_ name: String) -> MTLTexture {
        if let t = luts[name] { return t }
        let d = MTLTextureDescriptor()
        d.textureType = .type3D; d.pixelFormat = .rgba16Float
        d.width = 33; d.height = 33; d.depth = 33
        let t = device.makeTexture(descriptor: d)!
        let data = try! Data(contentsOf: Bundle.main.url(forResource: name, withExtension: "lut")!)
        data.withUnsafeBytes { t.replace(region: MTLRegionMake3D(0, 0, 0, 33, 33, 33), mipmapLevel: 0, slice: 0, withBytes: $0.baseAddress!, bytesPerRow: 33 * 8, bytesPerImage: 33 * 33 * 8) }
        luts[name] = t
        return t
    }

    func run(_ image: CIImage, _ params: PixelParams, lut name: String?) -> CIImage {
        let box = image.extent
        let w = Int(box.width), h = Int(box.height)
        if input?.width != w || input?.height != h { input = texture(w, h) }
        let out = texture(w, h)
        guard let cmd = queue.makeCommandBuffer() else { return image }
        ci.render(image, to: input!, commandBuffer: cmd, bounds: box, colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!)
        guard let enc = cmd.makeComputeCommandEncoder() else { return image }
        var p = params
        frame += 1
        p.frame = Float(frame % 4096)
        enc.setComputePipelineState(pipeline)
        enc.setTexture(input, index: 0); enc.setTexture(out, index: 1); enc.setTexture(lut(name ?? "Vision3_50D"), index: 2)
        enc.setBytes(&p, length: MemoryLayout<PixelParams>.stride, index: 0)
        enc.dispatchThreads(MTLSize(width: w, height: h, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        enc.endEncoding()
        cmd.commit(); cmd.waitUntilCompleted()
        return CIImage(mtlTexture: out, options: [.colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!]) ?? image
    }
}
