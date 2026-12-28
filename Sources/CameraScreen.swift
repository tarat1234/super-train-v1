import SwiftUI
import AVKit

struct VolumeShutter: UIViewRepresentable {
    let action: () -> Void
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.addInteraction(AVCaptureEventInteraction { event in if event.phase == .began { action() } })
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

struct Viewfinder: View {
    @ObservedObject var screen: Screen
    var body: some View {
        ZStack {
            Color.black
            if let f = screen.image { Image(uiImage: f).resizable().scaledToFit() }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct CameraScreen: View {
    @StateObject private var m = CameraModel()
    @State private var panel = false
    private let shelves = ["Film cameras", "CCD digicams", "Modern sims", "Super 8", "Film cine", "Camcorders"]

    private var ink: Color {
        switch m.cam.kind {
        case .film: return Color(red: 0.95, green: 0.82, blue: 0.60)
        case .ccd: return Color(red: 0.78, green: 0.87, blue: 1.0)
        case .sim: return Color(white: 0.95)
        case .super8, .cine: return Color(red: 1.0, green: 0.68, blue: 0.40)
        case .camcorder: return Color(red: 0.62, green: 0.95, blue: 0.85)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(m.cam.name).font(.system(.title3, design: .serif).italic())
            Viewfinder(screen: m.screen)
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(ink.opacity(0.35), lineWidth: 1))
                .overlay(alignment: .top) {
                    if !m.status.isEmpty { Text(m.status).font(.footnote).padding(10).background(.ultraThinMaterial, in: Capsule()).padding(10) }
                }
                .overlay(alignment: .bottom) { if panel { controls } }
            reels
            cameras
            tabs
            bottom
        }
        .padding(.horizontal, 12)
        .foregroundStyle(ink)
        .tint(ink)
        .background(LinearGradient(colors: [ink.opacity(0.22), .black], startPoint: .top, endPoint: .center).background(Color.black).ignoresSafeArea())
        .background(VolumeShutter { m.shutterPressed() })
        .onAppear { m.start() }
    }

    private func chip(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { UISelectionFeedbackGenerator().selectionChanged(); action() } label: {
            Text(title).font(.system(.subheadline, design: .serif)).lineLimit(1)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(on ? ink.opacity(0.28) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? ink : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func strip<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content() }.padding(.vertical, 1) }
    }

    private var reels: some View {
        strip { ForEach(Catalog.reels(for: m.cam)) { r in chip(r.name, r == m.reel) { m.reel = r } } }
    }

    private var cameras: some View {
        strip { ForEach(Catalog.cams.filter { $0.shelf == m.cam.shelf }) { c in chip(c.name, c == m.cam) { if c != m.cam { m.cam = c } } } }
            .disabled(m.recording)
    }

    private var tabs: some View {
        strip {
            ForEach(shelves, id: \.self) { s in
                chip(s, s == m.cam.shelf) {
                    if s != m.cam.shelf, let first = Catalog.cams.first(where: { $0.shelf == s }) { m.cam = first }
                }
            }
        }
        .disabled(m.recording)
    }

    private var bottom: some View {
        HStack {
            HStack {
                if m.cam.flash { chip("Flash", m.flash) { m.flash.toggle() } }
                chip("Date", m.stamp) { m.stamp.toggle() }
            }
            .frame(maxWidth: .infinity)
            Button { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(); m.shutterPressed() } label: {
                Circle().fill(m.cam.isVideo ? Color.red : ink).frame(width: 64, height: 64)
                    .padding(5).overlay(Circle().stroke(ink, lineWidth: 2))
                    .overlay { if m.recording { RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 22, height: 22) } }
            }
            HStack {
                if m.cam.ratios.count > 1 {
                    chip("Ratio", false) {
                        let i = m.cam.ratios.firstIndex(of: m.ratio) ?? 0
                        m.ratio = m.cam.ratios[(i + 1) % m.cam.ratios.count]
                    }
                    .disabled(m.recording)
                }
                chip("Adjust", panel) { panel.toggle() }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var controls: some View {
        VStack {
            if m.cam.manual { Toggle("Manual", isOn: $m.manual) }
            if m.manual {
                row("ISO \(Int(m.iso))", $m.iso, 50...3200)
                row("1/\(Int(m.shutter))", $m.shutter, 30...4000)
                row("Focus", $m.focus, 0...1)
                row("\(Int(m.kelvin))K", $m.kelvin, 2500...8000)
            } else {
                row(String(format: "EV %+.1f", m.ev), $m.ev, -2...2)
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(8)
    }

    private func row(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).font(.caption.monospacedDigit()).frame(width: 70, alignment: .leading)
            Slider(value: value, in: range)
        }
    }
}
