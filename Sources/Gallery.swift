import SwiftUI
import Photos
import AVKit

struct Gallery: View {
    let ids: [String]
    @State private var open: PHAsset?
    private var assets: [PHAsset] {
        let r = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        return (0..<r.count).map { r.object(at: $0) }.reversed()
    }
    var body: some View {
        ScrollView {
            Text("Your Shots").font(.custom("Didot", size: 28)).padding(.top, 24)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                ForEach(assets, id: \.localIdentifier) { a in
                    Shot(asset: a, side: 400).aspectRatio(1, contentMode: .fit).clipped()
                        .overlay { if a.mediaType == .video { Image(systemName: "play.fill") } }
                        .onTapGesture { open = a }
                }
            }
        }
        .sheet(item: $open) { a in
            if a.mediaType == .video { Clip(asset: a) } else { Shot(asset: a, side: 2400, fit: true) }
        }
    }
}

extension PHAsset: @retroactive Identifiable { public var id: String { localIdentifier } }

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
