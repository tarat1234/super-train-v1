import AVFoundation
import Photos
import UIKit
import CoreImage

final class Screen: ObservableObject { @Published var image: UIImage? }

final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate,
    AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let screen = Screen() // separate, so video frames never redraw the controls
    @Published var stamp = false { didSet { sync() } }
    @Published var status = ""
    @Published var recording = false
    @Published var cam = Catalog.cams[0] { didSet { reel = Catalog.reels(for: cam)[0]; ratio = cam.ratios[0]; mode = "Auto"; flash = 0; night = false; mm = Catalog.defaultLens(cam); apply() } }
    @Published var reel = Catalog.stillReels[0] { didSet { sync(); expose() } }
    @Published var mm = 24.0 { didSet { lens() } }
    @Published var thumb: UIImage?
    @Published var ids = UserDefaults.standard.stringArray(forKey: "shots") ?? []
    private var input: AVCaptureDeviceInput?
    private var zoom = 1.0, shotZoom = 1.0
    @Published var ratio = 2.0 / 3 { didSet { sync() } }
    @Published var manual = false { didSet { expose() } }
    @Published var flash = 0 // off, auto, on
    @Published var night = false { didSet { let n = night; queue.async { self.nightOn = n } } }
    @Published var mode = "Auto" { didSet { manual = mode == "Pro"; ev = 0; let r = mode == "Real Life"; queue.async { self.real = r } } }
    private var nightOn = false, real = false
    private var shotScene = Ambience()
    @Published var iso = 200.0 { didSet { expose() } }
    @Published var shutter = 125.0 { didSet { expose() } }
    @Published var focus = 0.8 { didSet { expose() } }
    @Published var kelvin = 5500.0 { didSet { expose() } }
    @Published var ev = 0.0 { didSet { expose() } }

    private let session = AVCaptureSession()
    private let photo = AVCapturePhotoOutput(), video = AVCaptureVideoDataOutput(), audio = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "shelf.camera")
    private let ci = CIContext()
    private var device: AVCaptureDevice?
    private var look = (Catalog.cams[0], Catalog.stillReels[0], 2.0 / 3, false)
    private var shot = (Catalog.cams[0], Catalog.stillReels[0], 2.0 / 3, false)
    private var writer: AVAssetWriter?, vIn: AVAssetWriterInput?, aIn: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var wantRecord = false

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else { return self.say("Allow camera access in Settings") }
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                self.queue.async { self.configure() }
            }
        }
    }

    private func configure() {
        guard device == nil, let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: d) else { return }
        device = d
        self.input = input
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.addInput(input)
        if let mic = AVCaptureDevice.default(for: .audio), let m = try? AVCaptureDeviceInput(device: mic), session.canAddInput(m) {
            session.addInput(m)
        }
        for o in [photo, video, audio] as [AVCaptureOutput] where session.canAddOutput(o) { session.addOutput(o) }
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        video.alwaysDiscardsLateVideoFrames = true
        video.setSampleBufferDelegate(self, queue: queue)
        audio.setSampleBufferDelegate(self, queue: queue)
        session.commitConfiguration()
        session.startRunning()
        DispatchQueue.main.async { self.mm = Catalog.defaultLens(self.cam); self.apply(); self.refreshThumb() }
    }

    private func sync() {
        let l = (cam, reel, ratio, stamp)
        queue.async { self.look = l }
    }

    private func apply() {
        sync()
        let c = cam
        queue.async {
            guard let d = self.device else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = c.isVideo ? .hd1920x1080 : .photo
            self.session.commitConfiguration()
            for o in [self.photo, self.video] as [AVCaptureOutput] { o.connection(with: .video)?.videoRotationAngle = 90 }
            if (try? d.lockForConfiguration()) != nil {
                d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: c.fps)
                d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: c.fps)
                d.unlockForConfiguration()
            }
            DispatchQueue.main.async { self.expose() }
        }
    }

    private func expose() {
        let (m, i, sh, f, k, e) = (manual, iso, shutter, focus, kelvin, ev)
        let digital = cam.kind == .ccd || cam.kind == .sim || cam.kind == .camcorder
        let balance = (cam.kind == .super8 || cam.kind == .cine) ? LabStock.all[reel.name]?.kelvin : nil
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            defer { d.unlockForConfiguration() }
            if m {
                let format = d.activeFormat
                let time = CMTime(value: 1, timescale: CMTimeScale(sh))
                d.setExposureModeCustom(duration: CMTimeClampToRange(time, range: CMTimeRange(start: format.minExposureDuration, end: format.maxExposureDuration)),
                                        iso: min(max(Float(i), format.minISO), format.maxISO))
                d.setFocusModeLocked(lensPosition: Float(f))
                var g = d.deviceWhiteBalanceGains(for: .init(temperature: Float(k), tint: 0))
                let top = d.maxWhiteBalanceGain
                g.redGain = min(max(g.redGain, 1), top); g.greenGain = min(max(g.greenGain, 1), top); g.blueGain = min(max(g.blueGain, 1), top)
                d.setWhiteBalanceModeLocked(with: g)
            } else {
                d.exposureMode = .continuousAutoExposure
                d.focusMode = .continuousAutoFocus
                if let balance {
                    var g = d.deviceWhiteBalanceGains(for: .init(temperature: balance, tint: 0))
                    let top = d.maxWhiteBalanceGain
                    g.redGain = min(max(g.redGain, 1), top); g.greenGain = min(max(g.greenGain, 1), top); g.blueGain = min(max(g.blueGain, 1), top)
                    d.setWhiteBalanceModeLocked(with: g)
                } else { d.whiteBalanceMode = .continuousAutoWhiteBalance }
                d.setExposureTargetBias(Float(e) - (digital ? 0 : 0.35))
            }
        }
    }

    private func lens() {
        let want = mm, busy = recording
        queue.async {
            guard let current = self.device else { return }
            let type: AVCaptureDevice.DeviceType = want < 24 ? .builtInUltraWideCamera : want >= 77 ? .builtInTelephotoCamera : .builtInWideAngleCamera
            var active = current
            if !busy, type != current.deviceType, let old = self.input,
               let d = AVCaptureDevice.default(type, for: .video, position: .back), let new = try? AVCaptureDeviceInput(device: d) {
                self.session.beginConfiguration()
                self.session.removeInput(old)
                if self.session.canAddInput(new) { self.session.addInput(new); self.input = new; self.device = d; active = d }
                else { self.session.addInput(old) }
                self.session.commitConfiguration()
                DispatchQueue.main.async { self.apply() }
            }
            let base = active.deviceType == .builtInUltraWideCamera ? 13.0 : active.deviceType == .builtInTelephotoCamera ? 77 : 24
            self.zoom = max(1, want / base)
        }
    }

    private func scene() -> Ambience {
        var s = Ambience(); s.night = nightOn
        guard let d = device else { return s }
        s.dim = min(max(log2(Double(d.iso) / 100) / 3, 0), 1)
        var g = d.deviceWhiteBalanceGains
        let top = d.maxWhiteBalanceGain
        g.redGain = min(max(g.redGain, 1), top); g.greenGain = min(max(g.greenGain, 1), top); g.blueGain = min(max(g.blueGain, 1), top)
        s.cast = min(max((5200 - Double(d.temperatureAndTintValues(for: g).temperature)) / 2400, 0), 1)
        return s
    }

    private func zoomed(_ i: CIImage, _ z: Double) -> CIImage {
        let e = i.extent
        let r = e.insetBy(dx: e.width * (1 - 1 / z) / 2, dy: e.height * (1 - 1 / z) / 2)
        return i.cropped(to: r).transformed(by: .init(translationX: -r.minX, y: -r.minY))
            .transformed(by: .init(scaleX: z, y: z))
    }

    func focusAt(_ x: Double, _ y: Double) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            let p = CGPoint(x: 0.5 + (y - 0.5) / self.zoom, y: 0.5 - (x - 0.5) / self.zoom)
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = p; d.focusMode = .continuousAutoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = p; d.exposureMode = .continuousAutoExposure }
            d.unlockForConfiguration()
        }
    }

    func refreshThumb() {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).lastObject else { thumb = nil; return }
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 200, height: 200), contentMode: .aspectFill, options: nil) { i, _ in self.thumb = i }
    }

    func shutterPressed() {
        if cam.isVideo {
            recording.toggle()
            let on = recording
            queue.async { self.wantRecord = on; if !on { self.finish() } }
            return
        }
        let fire = cam.flash ? flash : 0
        queue.async {
            guard let raw = self.photo.availableRawPhotoPixelFormatTypes.first(where: { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }) else { return self.say("RAW not ready") }
            self.shot = self.look
            self.shotZoom = self.zoom
            let s = AVCapturePhotoSettings(rawPixelFormatType: raw)
            s.photoQualityPrioritization = .speed
            let fm = [AVCaptureDevice.FlashMode.off, .auto, .on][fire]
            if self.photo.supportedFlashModes.contains(fm) { s.flashMode = fm }
            self.shotScene = self.scene()
            self.shotScene.leak = self.real && self.look.0.kind == .film && Double.random(in: 0...1) < 0.15
            self.photo.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto p: AVCapturePhoto, error: Error?) {
        guard let data = p.fileDataRepresentation() else { return say("Capture failed") }
        queue.async {
            let (c, r, ratio, st) = self.shot
            let develop = CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image")
            // switch off the phone-style processing
            if develop?.isLocalToneMapSupported == true { develop?.localToneMapAmount = 0 }
            if develop?.isSharpnessSupported == true { develop?.sharpnessAmount = 0.15 }
            if develop?.isLuminanceNoiseReductionSupported == true { develop?.luminanceNoiseReductionAmount = 0.1 }
            guard let base = develop?.outputImage,
                  let jpg = self.ci.jpegRepresentation(of: Engine.render(self.zoomed(base, self.shotZoom), cam: c, reel: r, ratio: ratio, stamp: st, scene: self.shotScene),
                                                       colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) else { return self.say("Develop failed") }
            self.save { $0.addResource(with: .photo, data: jpg, options: nil) }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let time = CMSampleBufferGetPresentationTimeStamp(sample)
        if output === audio {
            if writer?.status == .writing, aIn?.isReadyForMoreMediaData == true { aIn?.append(sample) }
            return
        }
        guard let px = CMSampleBufferGetImageBuffer(sample) else { return }
        let (c, r, ratio, st) = look
        let img = Engine.render(zoomed(CIImage(cvPixelBuffer: px), zoom), cam: c, reel: r, ratio: ratio, stamp: st, scene: scene())
        if wantRecord {
            if writer == nil { begin(img.extent.size, time) }
            if vIn?.isReadyForMoreMediaData == true, let pool = adaptor?.pixelBufferPool {
                var out: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
                if let out { ci.render(img, to: out); adaptor?.append(out, withPresentationTime: time) }
            }
        }
        if let cg = ci.createCGImage(img, from: img.extent) {
            DispatchQueue.main.async { self.screen.image = UIImage(cgImage: cg) }
        }
    }

    private func begin(_ size: CGSize, _ time: CMTime) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return say("Cannot record") }
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)])
        v.expectsMediaDataInRealTime = true
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: look.0.kind == .camcorder ? 22050 : 44100, AVNumberOfChannelsKey: 1])
        a.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height)])
        w.add(v); w.add(a)
        w.startWriting(); w.startSession(atSourceTime: time)
        writer = w; vIn = v; aIn = a
    }

    private func finish() {
        guard let w = writer else { return }
        writer = nil
        vIn?.markAsFinished(); aIn?.markAsFinished()
        w.finishWriting {
            guard w.status == .completed else { return self.say("Recording failed") }
            self.save { $0.addResource(with: .video, fileURL: w.outputURL, options: nil) }
        }
    }

    private func save(_ build: @escaping (PHAssetCreationRequest) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in
            var id: String?
            PHPhotoLibrary.shared().performChanges {
                let r = PHAssetCreationRequest.forAsset()
                build(r)
                id = r.placeholderForCreatedAsset?.localIdentifier
            } completionHandler: { ok, e in
                self.say(ok ? "Saved" : "Save failed \((e as NSError?)?.code ?? 0)")
                guard ok, let id else { return }
                DispatchQueue.main.async {
                    self.ids.append(id)
                    UserDefaults.standard.set(self.ids, forKey: "shots")
                    self.refreshThumb()
                }
            }
        }
    }

    private func say(_ t: String) {
        DispatchQueue.main.async {
            self.status = t
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self.status == t { self.status = "" } }
        }
    }
}
