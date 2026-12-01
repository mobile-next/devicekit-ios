import SwiftUI
import PhotosUI
import Photos
import UIKit

@available(iOS 16.0, *)
struct ContentView: View {
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []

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
            .task(id: selectedItems) {
                await loadSelectedPhotos()
            }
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
