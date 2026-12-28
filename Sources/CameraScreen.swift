import SwiftUI

struct CameraScreen: View {
    @StateObject private var m = CameraModel()

    private var theme: (bg: Color, ink: Color) {
        switch m.cam.kind {
        case .film: return (Color(red: 0.13, green: 0.08, blue: 0.05), Color(red: 0.93, green: 0.85, blue: 0.68))
        case .ccd: return (Color(red: 0.14, green: 0.15, blue: 0.19), Color(red: 0.80, green: 0.88, blue: 1.0))
        case .sim: return (.black, .white)
        case .super8, .cine: return (Color(red: 0.14, green: 0.04, blue: 0.04), Color(red: 1.0, green: 0.78, blue: 0.45))
        case .camcorder: return (Color(red: 0.02, green: 0.05, blue: 0.22), .white)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            Menu(m.cam.name) {
                ForEach(["Film cameras", "CCD digicams", "Modern sims", "Super 8", "Film cine", "Camcorders"], id: \.self) { shelf in
                    Section(shelf) { ForEach(Catalog.cams.filter { $0.shelf == shelf }) { c in Button(c.name) { m.cam = c } } }
                }
            }
            .font(.system(.title2, design: .serif))
            .disabled(m.recording)

            ZStack {
                Color.black
                if let f = m.frame { Image(uiImage: f).resizable().scaledToFit() }
            }
            .frame(maxHeight: .infinity)

            Text(m.status).font(.footnote)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(Catalog.reels(for: m.cam)) { r in
                        Button(r.name) { m.reel = r }
                            .padding(8)
                            .background(r == m.reel ? theme.ink.opacity(0.25) : .clear, in: Capsule())
                    }
                }
            }
            HStack(spacing: 20) {
                if m.cam.ratios.count > 1 {
                    Button("Ratio") {
                        let i = m.cam.ratios.firstIndex(of: m.ratio) ?? 0
                        m.ratio = m.cam.ratios[(i + 1) % m.cam.ratios.count]
                    }.disabled(m.recording)
                }
                if m.cam.flash { Button(m.flash ? "Flash on" : "Flash off") { m.flash.toggle() } }
                if m.cam.manual { Button(m.manual ? "Manual" : "Auto") { m.manual.toggle() } }
            }
            if m.manual {
                row("ISO \(Int(m.iso))", $m.iso, 50...3200)
                row("1/\(Int(m.shutter))", $m.shutter, 30...4000)
                row("Focus", $m.focus, 0...1)
                row("\(Int(m.kelvin))K", $m.kelvin, 2500...8000)
            } else {
                row(String(format: "EV %+.1f", m.ev), $m.ev, -2...2)
            }
            Button { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(); m.shutterPressed() } label: {
                Circle().fill(m.cam.isVideo ? .red : theme.ink).frame(width: 68, height: 68)
                    .overlay { if m.recording { Rectangle().fill(.white).frame(width: 22, height: 22) } }
            }
        }
        .padding(.horizontal)
        .foregroundStyle(theme.ink)
        .tint(theme.ink)
        .background(theme.bg.ignoresSafeArea())
        .onAppear { m.start() }
    }

    private func row(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).font(.caption.monospacedDigit()).frame(width: 70, alignment: .leading)
            Slider(value: value, in: range)
        }
    }
}
