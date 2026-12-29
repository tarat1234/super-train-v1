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
        
    }
}

extension View {
    @ViewBuilder func glass<S: Shape>(_ shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) { glassEffect(.regular.interactive(), in: shape) }
        else { background(.ultraThinMaterial, in: shape) }
        #else
        background(.ultraThinMaterial, in: shape)
        #endif
    }
}

private let gold = Color(red: 1, green: 0.82, blue: 0.2)
private func classy(_ size: CGFloat) -> Font { .custom("Optima-Regular", size: size) }

private func icon(_ c: Cam) -> (String, Color) {
    let colors: [Color] = [.orange, .gray, .brown, .blue, .red, .indigo, .pink, .teal, .mint, .yellow, .purple, .cyan, .green, .blue]
    let symbol: String
    switch c.kind {
    case .film: symbol = "camera.fill"
    case .ccd: symbol = "camera.compact.fill"
    case .sim: symbol = "camera.aperture"
    case .super8, .cine: symbol = "movieclapper.fill"
    case .camcorder: symbol = "video.fill"
    }
    return (symbol, colors[(Catalog.cams.firstIndex(of: c) ?? 0) % colors.count])
}

struct CameraScreen: View {
    @StateObject private var m = CameraModel()
    @State private var picking = false
    @State private var settings = false
    @State private var gallery = false
    @State private var tap: CGPoint?
    @State private var pinchStart: Double?
    private let shelves = ["Film cameras", "CCD digicams", "Modern digicams", "Super 8", "Film cine", "Camcorders"]

    var body: some View {
        VStack(spacing: 14) {
            top
            viewfinder
            reels
            Text(Catalog.hint[m.reel.name] ?? " ").font(classy(12)).opacity(0.5)
            bottom
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .background(VolumeShutter { m.shutterPressed() })
        .onAppear { m.start() }
        .sheet(isPresented: $picking) { cameraSheet }
        .sheet(isPresented: $settings) { settingsSheet }
        .sheet(isPresented: $gallery, onDismiss: m.refreshThumb) { Gallery(ids: m.ids) }
    }

    private func round(_ symbol: String, on: Bool = false) -> some View {
        Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(on ? gold : .white)
            .frame(width: 48, height: 48).glass(Circle())
    }

    private var top: some View {
        HStack {
            Button { m.flash = (m.flash + 1) % 3 } label: { round(["bolt.slash", "bolt.badge.a", "bolt.fill"][m.flash], on: m.flash > 0) }
                .disabled(!m.cam.flash).opacity(m.cam.flash ? 1 : 0.35)
            Spacer()
            Menu {
                ForEach(shelves, id: \.self) { s in
                    Button(s) { if let c = Catalog.cams.first(where: { $0.shelf == s }) { m.cam = c } }
                }
            } label: { round("books.vertical") }
            .disabled(m.recording)
            Spacer()
            Button { settings = true } label: { round("gearshape") }
        }
        .padding(.horizontal, 24)
    }

    private var viewfinder: some View {
        Viewfinder(screen: m.screen)
            .overlay {
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { p in
                            tap = p
                            // map through the letterboxed picture, not the whole box
                            let w = min(g.size.width, g.size.height * m.ratio), h = w / m.ratio
                            m.focusAt((p.x - (g.size.width - w) / 2) / w, (p.y - (g.size.height - h) / 2) / h)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if tap == p { tap = nil } }
                        }
                    if let tap {
                        RoundedRectangle(cornerRadius: 8).stroke(gold, lineWidth: 1.5).frame(width: 76, height: 76)
                            .position(tap).allowsHitTesting(false)
                    }
                }
            }
            .overlay(alignment: .top) {
                VStack(spacing: 6) {
                    Text(m.cam.name).font(.custom("Didot", size: 17)).padding(.horizontal, 14).padding(.vertical, 6).glass(Capsule())
                    if !m.status.isEmpty { Text(m.status).font(classy(13)).padding(8).glass(Capsule()) }
                }
                .padding(8)
            }
            .overlay(alignment: .bottom) { zoomBar.padding(10) }
            .overlay(alignment: .topTrailing) {
                if m.cam.kind == .camcorder { Button { m.night.toggle() } label: { round("moon.fill", on: m.night) }.padding(8) }
            }
            .simultaneousGesture(MagnificationGesture()
                .onChanged { v in
                    let l = Catalog.lenses(m.cam)
                    guard l.count > 1 else { return }
                    if pinchStart == nil { pinchStart = m.mm }
                    m.mm = min(max((pinchStart ?? m.mm) * v, l[0]), l[l.count - 1])
                }
                .onEnded { _ in pinchStart = nil })
    }

    @ViewBuilder private var zoomBar: some View {
        let l = Catalog.lenses(m.cam)
        if Catalog.zooms(m.cam) {
            HStack {
                Text("W")
                Slider(value: $m.mm, in: l[0]...l[l.count - 1]).tint(gold)
                Text("T")
                Text(String(format: "%.1f×", m.mm / l[0])).font(classy(13).monospacedDigit())
            }
            .padding(.horizontal, 16).frame(height: 44).glass(Capsule())
        } else {
            HStack(spacing: 10) {
                ForEach(l, id: \.self) { f in
                    Button { m.mm = f } label: {
                        Text("\(Int(f))mm").font(classy(13)).foregroundStyle(abs(m.mm - f) < 1 ? gold : .white)
                            .frame(width: 50, height: 50).glass(Circle())
                    }
                }
            }
        }
    }

    private var reels: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Catalog.reels(for: m.cam)) { r in
                    Button { UISelectionFeedbackGenerator().selectionChanged(); m.reel = r } label: {
                        HStack(spacing: 6) {
                            ReelArt(name: r.name)
                            Text(r.name.uppercased()).font(classy(14)).tracking(1.2)
                        }
                            .foregroundStyle(r == m.reel ? gold : .white.opacity(0.75))
                            .padding(.horizontal, 12).frame(height: 44).contentShape(Rectangle())
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var bottom: some View {
        HStack {
            Button { gallery = true } label: {
                Group {
                    if let t = m.thumb { Image(uiImage: t).resizable().scaledToFill() }
                    else { Image(systemName: "photo") }
                }
                .frame(width: 58, height: 58).glass(RoundedRectangle(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(m.recording)
            Spacer()
            Button { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(); m.shutterPressed() } label: {
                Circle() // red soft-release button in a chrome collar
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.35, blue: 0.3), Color(red: 0.62, green: 0.02, blue: 0.04)], center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: 52))
                    .frame(width: 66, height: 66)
                    .overlay { if m.recording { RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 20, height: 20) } }
                    .padding(7)
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, .gray, .white.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 4))
            }
            Spacer()
            Button { picking = true } label: {
                CamArt(cam: m.cam).frame(width: 62, height: 62).glass(Circle())
            }
            .disabled(m.recording)
        }
        .padding(.horizontal, 28).padding(.bottom, 8)
    }

    private var cameraSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Cameras").font(.custom("Didot", size: 28))
                Text(m.cam.shelf).font(classy(14)).opacity(0.6)
                ForEach(Catalog.cams.filter { $0.shelf == m.cam.shelf }) { c in
                    Button { m.cam = c; picking = false } label: {
                        HStack(spacing: 16) {
                            CamArt(cam: c)
                            Text(c.name).font(classy(18))
                            Text(Catalog.era[c.name] ?? "").font(classy(13)).opacity(0.45)
                            Spacer()
                            if c == m.cam { Text("Selected").font(classy(13)).foregroundStyle(gold) }
                        }
                        .padding(12)
                        .background(c == m.cam ? gold.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(.ultraThinMaterial)
        .preferredColorScheme(.dark)
    }

    private var settingsSheet: some View {
        Form {
            Section {
                Picker("Mode", selection: $m.mode) { ForEach(["Auto", "Real Life", "Pro"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
                Text(m.mode == "Auto" ? "Camera decides. You can nudge exposure." : m.mode == "Real Life" ? "No corrections. Film may get light leaks." : "Full control of exposure, focus and colour.").font(classy(13)).opacity(0.6)
            }
            Toggle("Date stamp", isOn: $m.stamp)
            if m.cam.ratios.count > 1 {
                Picker("Aspect ratio", selection: $m.ratio) {
                    ForEach(m.cam.ratios, id: \.self) { r in Text(label(r)).tag(r) }
                }
                .disabled(m.recording)
            }
            if m.manual {
                row("ISO \(Int(m.iso))", $m.iso, 50...3200)
                row("Shutter 1/\(Int(m.shutter))", $m.shutter, 30...4000)
                row("Focus", $m.focus, 0...1)
                row("White balance \(Int(m.kelvin))K", $m.kelvin, 2500...8000)
            } else if m.mode == "Auto" {
                row(String(format: "Exposure %+.1f", m.ev), $m.ev, -2...2)
            }
        }
        .font(classy(16))
        .tint(gold)
        .scrollContentBackground(.hidden)
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }

    private func label(_ r: Double) -> String {
        let all: [(Double, String)] = [(1, "1:1"), (3.0/4, "4:3"), (2.0/3, "3:2"), (9.0/16, "16:9"), (1.0/2.39, "2.39:1")]
        return all.first { abs($0.0 - r) < 0.01 }?.1 ?? ""
    }

    private func row(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) { Text(title); Slider(value: value, in: range) }
    }
}

struct DrawnCamArt: View {
    let cam: Cam
    var body: some View {
        let i = Catalog.cams.firstIndex(of: cam) ?? 0
        let shell: [Color] = [.yellow, .gray, .brown, Color(white: 0.3), .red, Color(white: 0.75), .pink, Color(white: 0.2), .blue, Color(white: 0.15), .brown, Color(white: 0.25), .gray, Color(white: 0.35), Color(white: 0.7)]
        let video = cam.isVideo
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(shell[i % shell.count]).frame(width: video ? 26 : 12, height: 7).offset(x: video ? -4 : -9, y: -15)
            RoundedRectangle(cornerRadius: cam.kind == .film ? 5 : 8).fill(shell[i % shell.count].gradient).frame(width: video ? 34 : 44, height: 28)
            Circle().fill(.black).overlay(Circle().stroke(Color(white: 0.8), lineWidth: 2))
                .overlay(Circle().fill(.white.opacity(0.6)).frame(width: 4).offset(x: -3, y: -3))
                .frame(width: 19).offset(x: video ? 18 : 3, y: 1)
        }
        .frame(width: 48, height: 40)
    }
}

struct DrawnReelArt: View {
    let name: String
    private var tint: Color {
        if name.contains("Fuji") { return .green }
        if name.contains("CineStill") { return .red }
        if ["Ilford", "Tri-X", "T-Max", "Double"].contains(where: { name.contains($0) }) { return Color(white: 0.75) }
        if name.contains("Portra") { return Color(red: 0.55, green: 0.35, blue: 0.7) }
        if name.contains("Ektar") { return .orange }
        return .yellow
    }
    private var speed: String {
        name.split(separator: " ").first { $0.first?.isNumber == true }.map { String($0) } ?? ""
    }
    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(Color(red: 0.35, green: 0.2, blue: 0.1)).frame(width: 12, height: 17).offset(x: 17, y: 3)
            VStack(spacing: 0) {
                Capsule().fill(Color(white: 0.6)).frame(width: 8, height: 4)
                RoundedRectangle(cornerRadius: 3).fill(tint.gradient).frame(width: 20, height: 26)
                    .overlay {
                        Text(speed).font(.system(size: 7, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 20, height: 10).background(.black.opacity(0.75))
                    }
                Capsule().fill(Color(white: 0.45)).frame(width: 22, height: 3)
            }
        }
        .frame(width: 30, height: 34, alignment: .leading)
    }
}

struct CamArt: View {
    let cam: Cam
    var body: some View {
        if let photo = userPhoto(cam.name) { Image(uiImage: photo).resizable().scaledToFit().frame(width: 48, height: 40) }
        else { DrawnCamArt(cam: cam) }
    }
}

struct ReelArt: View {
    let name: String
    var body: some View {
        if let photo = userPhoto(name) { Image(uiImage: photo).resizable().scaledToFit().frame(width: 30, height: 34) }
        else { DrawnReelArt(name: name) }
    }
}

// Pictures placed in the app's Files folder, named exactly like the camera or film.
private let photoCache = NSCache<NSString, UIImage>()
func userPhoto(_ name: String) -> UIImage? {
    if let hit = photoCache.object(forKey: name as NSString) { return hit }
    let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    for ext in ["png", "jpg", "jpeg"] {
        if let big = UIImage(contentsOfFile: folder.appendingPathComponent(name + "." + ext).path),
           let small = big.preparingThumbnail(of: CGSize(width: 160, height: 160 * big.size.height / big.size.width)) {
            photoCache.setObject(small, forKey: name as NSString)
            return small
        }
    }
    return nil
}
