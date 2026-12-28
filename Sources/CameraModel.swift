import AVFoundation
import Photos

final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "shelf.camera")
    private var jpeg: Data?
    private var raw: Data?
    private var configured = false

    @Published var status = "Starting…"
    @Published var busy = true

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else { return self.report("Allow camera access in Settings") }
            self.queue.async { self.configure() }
        }
    }

    private func configure() {
        if configured {
            if !session.isRunning { session.startRunning() }
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        // Bayer RAW needs a single physical camera, not the combined "triple" device.
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            return report("Could not open the camera")
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        output.connection(with: .video)?.videoRotationAngle = 90
        configured = true
        session.startRunning()
        report("Ready")
    }

    func capture() {
        busy = true
        status = "Shooting…"
        queue.async {
            guard let format = self.output.availableRawPhotoPixelFormatTypes
                .first(where: { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }) else {
                return self.report("Bayer RAW is not available")
            }
            self.jpeg = nil
            self.raw = nil
            let settings = AVCapturePhotoSettings(
                rawPixelFormatType: format,
                processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            settings.photoQualityPrioritization = .speed // required for Bayer RAW
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        if photo.isRawPhoto { raw = data } else { jpeg = data }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolved: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let error { return report("Capture failed: \(error.localizedDescription)") }
        guard let jpeg, let raw else { return report("Capture came back incomplete") }
        save(jpeg: jpeg, raw: raw)
    }

    private func save(jpeg: Data, raw: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized else { return self.report("Allow Photos access in Settings") }
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpeg, options: nil)
                request.addResource(with: .alternatePhoto, data: raw, options: nil)
            } completionHandler: { ok, error in
                self.report(ok ? "Saved to Photos with RAW"
                               : "Save failed: \(error?.localizedDescription ?? "unknown")")
            }
        }
    }

    private func report(_ text: String) {
        DispatchQueue.main.async {
            self.status = text
            self.busy = false
        }
    }
}
