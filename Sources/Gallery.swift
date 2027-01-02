import SwiftUI
import Photos
import AVKit

struct Gallery: View {
    let ids: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var open: String?
    @State private var version = 0
    init(ids: [String]) { self.ids = ids }
    private var assets: [PHAsset] {
        _ = version
        let r = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        return (0..<r.count).map { r.object(at: $0) }.reversed()
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                if assets.isEmpty { Text("No shots yet").opacity(0.5).padding(60) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                    ForEach(assets, id: \.localIdentifier) { a in
                        Shot(asset: a, side: 400).aspectRatio(3.0 / 4, contentMode: .fit).clipped()
                            .overlay(alignment: .bottomTrailing) { if a.mediaType == .video { Image(systemName: "play.circle.fill").padding(6) } }
                            .onTapGesture { open = a.localIdentifier }
                    }
                }
            }
            .navigationTitle("Your Shots")
            .toolbar { Button("Done") { dismiss() } }
            .navigationDestination(item: $open) { start in Pager(assets: assets, current: start) { version += 1; open = nil } }
        }
        .preferredColorScheme(.dark)
    }
}

struct Pager: View {
    let assets: [PHAsset]
    @State var current: String
    let deleted: () -> Void
    var body: some View {
        TabView(selection: $current) {
            ForEach(assets, id: \.localIdentifier) { a in
                Group { if a.mediaType == .video { Clip(asset: a) } else { Shot(asset: a, side: 2400, fit: true) } }.tag(a.localIdentifier)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(.black)
        .toolbar {
            Button(role: .destructive) {
                guard let a = assets.first(where: { $0.localIdentifier == current }) else { return }
                PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets([a] as NSArray) } completionHandler: { ok, _ in
                    if ok { DispatchQueue.main.async { deleted() } }
                }
            } label: { Image(systemName: "trash") }
        }
    }
}


struct Shot: View {
    let asset: PHAsset, side: CGFloat
    var fit = false
    @State private var image: UIImage?
    var body: some View {
        Color.black
            .overlay { if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill) } }
            .onAppear {
                PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: nil) { i, _ in image = i }
            }
    }
}

struct Clip: View {
    let asset: PHAsset
    @State private var player: AVPlayer?
    var body: some View {
        VideoPlayer(player: player).onAppear {
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: nil) { item, _ in
                DispatchQueue.main.async { player = AVPlayer(playerItem: item); player?.play() }
            }
        }
    }
}
