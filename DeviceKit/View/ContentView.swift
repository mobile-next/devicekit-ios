import SwiftUI
import PhotosUI
import Photos
import UIKit

@available(iOS 16.0, *)
struct ContentView: View {
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var photoAuthorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var body: some View {
        NavigationStack {
            Group {
                if images.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text("No Photos Selected")
                            .font(.headline)
                        Text("Choose photos from your iPhone library to view them here.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 3)], spacing: 3) {
                            ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 110, maxHeight: 150)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .padding(6)
                    }
                }
            }
            .navigationTitle("Phone Photos")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if photoAuthorization == .authorized {
                        PhotosPicker(
                            selection: $selectedItems,
                            maxSelectionCount: 100,
                            matching: .images,
                            photoLibrary: PHPhotoLibrary.shared()
                        ) {
                            Label("Choose Photos", systemImage: "plus")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if photoAuthorization != .authorized {
                    PermissionBanner(authorization: photoAuthorization, requestAccess: requestFullPhotoAccess)
                }
            }
            .task {
                await requestFullPhotoAccess()
            }
            .task(id: selectedItems) {
                if photoAuthorization == .authorized {
                    await loadSelectedPhotos()
                }
            }
        }
    }

    private func requestFullPhotoAccess() async {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current == .notDetermined {
            photoAuthorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        } else {
            photoAuthorization = current
        }
    }

    private func loadSelectedPhotos() async {
        var loadedImages: [UIImage] = []
        for item in selectedItems {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                loadedImages.append(image)
            }
        }
        images = loadedImages
    }
}

@available(iOS 16.0, *)
private struct PermissionBanner: View {
    let authorization: PHAuthorizationStatus
    let requestAccess: () async -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(authorization == .limited ? "Limited photo access is enabled." : "Full photo access is needed.")
                .font(.subheadline.weight(.semibold))
            Text("Allow access to your entire Photos library to use this app.")
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
            Button(authorization == .denied || authorization == .restricted ? "Open Settings" : "Allow Full Photo Access") {
                if authorization == .denied || authorization == .restricted {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } else {
                    Task { await requestAccess() }
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.regularMaterial)
    }
}
