import SwiftUI
import Photos
import UIKit
import AVKit

extension PHAsset: Identifiable {
    public var id: String { localIdentifier }
}

@available(iOS 16.0, *)
struct ContentView: View {
    @StateObject private var library = PhotoLibraryModel()
    @State private var selectedAsset: PHAsset?

    var body: some View {
        NavigationStack {
            Group {
                if library.authorization == .authorized || library.authorization == .limited {
                    if library.assets.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle").font(.system(size: 44)).foregroundColor(.secondary)
                            Text("No Photos").font(.headline)
                        }
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 3)], spacing: 3) {
                                ForEach(library.assets, id: \.localIdentifier) { asset in
                                    PhotoThumbnail(asset: asset, manager: library.imageManager)
                                        .frame(height: 110)
                                        .contentShape(Rectangle())
                                        .onTapGesture { selectedAsset = asset }
                                }
                            }.padding(6)
                        }
                    }
                } else {
                    PermissionView(authorization: library.authorization) { await library.requestAccess() }
                }
            }
            .navigationTitle("Phone Photos")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if library.authorization == .authorized || library.authorization == .limited {
                        Button { library.reload() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    }
                }
            }
            .task { await library.requestAccess() }
            .sheet(item: $selectedAsset) { asset in
                PhotoDetailView(asset: asset, imageManager: library.imageManager)
            }
        }
    }
}

@available(iOS 16.0, *)
private final class PhotoLibraryModel: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    let imageManager = PHCachingImageManager()

    override init() { super.init(); PHPhotoLibrary.shared().register(self) }
    deinit { PHPhotoLibrary.shared().unregisterChangeObserver(self) }

    @MainActor
    func requestAccess() async {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        authorization = current == .notDetermined
            ? await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            : current
        if authorization == .authorized || authorization == .limited { reload() }
    }

    @MainActor
    func reload() {
        guard authorization == .authorized || authorization == .limited else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                         PHAssetMediaType.image.rawValue,
                                         PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: options)
        var fetched: [PHAsset] = []
        fetched.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in fetched.append(asset) }
        assets = fetched
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) { Task { @MainActor in reload() } }

    static let imageRequestOptions: PHImageRequestOptions = {
        let options = PHImageRequestOptions()
        // requestImage may call its result handler more than once for opportunistic
        // delivery. The views use a single-result continuation, so request one
        // definitive image to avoid a continuation-resumed-twice crash.
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }()

    static let videoRequestOptions: PHVideoRequestOptions = {
        let options = PHVideoRequestOptions()
        options.deliveryMode = .automatic
        options.isNetworkAccessAllowed = true
        return options
    }()
}

@available(iOS 16.0, *)
private struct PhotoThumbnail: View {
    let asset: PHAsset
    let manager: PHCachingImageManager
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Rectangle().fill(Color.secondary.opacity(0.15)).overlay { ProgressView() } }
        }
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if asset.mediaType == .video {
                Image(systemName: "video.fill")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(5)
                    .background(.black.opacity(0.65), in: Circle())
                    .padding(5)
            }
        }
        .task(id: asset.localIdentifier) {
            image = await withCheckedContinuation { continuation in
                manager.requestImage(for: asset, targetSize: CGSize(width: 300, height: 300),
                                     contentMode: .aspectFill, options: PhotoLibraryModel.imageRequestOptions) {
                    image, _ in continuation.resume(returning: image)
                }
            }
        }
    }
}

@available(iOS 16.0, *)
private struct PhotoDetailView: View {
    let asset: PHAsset
    let imageManager: PHCachingImageManager
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var videoURL: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if asset.mediaType == .video, let videoURL {
                    VideoPlayer(player: AVPlayer(url: videoURL))
                        .ignoresSafeArea()
                } else if let image { Image(uiImage: image).resizable().scaledToFit() }
                else { ProgressView().tint(.white) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .task {
                if asset.mediaType == .video {
                    videoURL = await withCheckedContinuation { continuation in
                        imageManager.requestAVAsset(forVideo: asset, options: PhotoLibraryModel.videoRequestOptions) { avAsset, _, _ in
                            continuation.resume(returning: (avAsset as? AVURLAsset)?.url)
                        }
                    }
                } else {
                    image = await withCheckedContinuation { continuation in
                        imageManager.requestImage(for: asset,
                            targetSize: CGSize(width: asset.pixelWidth, height: asset.pixelHeight),
                            contentMode: .aspectFit, options: PhotoLibraryModel.imageRequestOptions) {
                            image, _ in continuation.resume(returning: image)
                            }
                    }
                }
            }
        }
    }
}

@available(iOS 16.0, *)
private struct PermissionView: View {
    let authorization: PHAuthorizationStatus
    let requestAccess: () async -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 44)).foregroundColor(.secondary)
            Text("Full photo access is needed").font(.headline)
            Text("Allow access to inspect your entire Photos library.")
                .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
            Button(authorization == .denied || authorization == .restricted ? "Open Settings" : "Allow Full Photo Access") {
                if authorization == .denied || authorization == .restricted {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } else { Task { await requestAccess() } }
            }.buttonStyle(.borderedProminent)
        }.padding()
    }
}
