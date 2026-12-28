import SwiftUI
import AVFoundation

struct Preview: UIViewRepresentable {
    let session: AVCaptureSession

    final class View: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> View {
        let view = View()
        let layer = view.layer as! AVCaptureVideoPreviewLayer
        layer.session = session
        layer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: View, context: Context) {}
}

struct CameraScreen: View {
    @StateObject private var camera = CameraModel()
    private let cream = Color(red: 0.93, green: 0.88, blue: 0.78)

    var body: some View {
        VStack(spacing: 20) {
            Preview(session: camera.session)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Text(camera.status)
                .font(.system(.footnote, design: .serif))
                .foregroundStyle(cream)
            Button {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                camera.capture()
            } label: {
                Circle()
                    .fill(cream)
                    .frame(width: 70, height: 70)
                    .padding(6)
                    .overlay(Circle().stroke(cream, lineWidth: 2))
            }
            .disabled(camera.busy)
            .opacity(camera.busy ? 0.4 : 1)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.09, green: 0.06, blue: 0.045).ignoresSafeArea())
        .onAppear { camera.start() }
    }
}
