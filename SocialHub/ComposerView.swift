import SwiftUI
import PhotosUI
import UIKit
import ImageIO

struct ComposerView: View {
    @AppStorage("socialhub.draft.text") private var savedText = ""
    @AppStorage("socialhub.draft.destinations") private var savedDestinations = "Instagram,Facebook"
    @State private var text = ""
    @State private var destinations: Set<SocialPlatform> = [.instagram, .facebook]
    @State private var photoData: [Data] = []
    @State private var photoImages: [UIImage] = []
    @State private var showingPhotoPicker = false
    @State private var showConfirm = false
    @State private var showDemoMessage = false
    private let maxCharacters = 5000

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("One post, many platforms").font(.title2.bold())
                        Text("Create once, choose your destinations, and share with one tap.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your message").font(.headline)
                        TextEditor(text: $text)
                            .frame(minHeight: 160)
                            .padding(8)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .accessibilityLabel("Post message")

                        HStack {
                            Text("\(text.count) / \(maxCharacters)")
                                .foregroundStyle(.secondary)
                            Spacer()
                            if text.count > maxCharacters {
                                Text("Limit exceeded").foregroundStyle(.red)
                            }
                        }
                        .font(.caption)

                        Button {
                            showingPhotoPicker = true
                        } label: {
                            Label("Add photos", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.medium))
                        }

                        if !photoImages.isEmpty {
                            ScrollView(.horizontal) {
                                HStack(spacing: 10) {
                                    ForEach(photoImages.indices, id: \.self) { index in
                                        Image(uiImage: photoImages[index])
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 90, height: 90)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                            .overlay(alignment: .topTrailing) {
                                                Button {
                                                    photoImages.remove(at: index)
                                                    photoData.remove(at: index)
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .symbolRenderingMode(.palette)
                                                        .foregroundStyle(.white, .black.opacity(0.65))
                                                }
                                                .padding(5)
                                            }
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Destinations").font(.headline)
                            Spacer()
                            Button(destinations.count == SocialPlatform.allCases.count ? "Clear all" : "Select all") {
                                if destinations.count == SocialPlatform.allCases.count {
                                    destinations.removeAll()
                                } else {
                                    destinations = Set(SocialPlatform.allCases)
                                }
                            }
                            .font(.subheadline)
                        }

                        Text("Select every account where you want this content to go.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        ForEach(SocialPlatform.allCases) { platform in
                            Button {
                                if destinations.contains(platform) {
                                    destinations.remove(platform)
                                } else {
                                    destinations.insert(platform)
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: platform.symbol)
                                        .foregroundStyle(platform.tint)
                                        .frame(width: 38, height: 38)
                                        .background(platform.tint.opacity(0.12))
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(platform.rawValue)
                                            .foregroundStyle(.primary)
                                            .font(.body.weight(.medium))
                                        Text("Not connected yet")
                                            .foregroundStyle(.secondary)
                                            .font(.caption)
                                    }
                                    Spacer()
                                    Image(systemName: destinations.contains(platform) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(destinations.contains(platform) ? .indigo : .secondary)
                                        .font(.title3)
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                    Button {
                        showConfirm = true
                    } label: {
                        Label("Post to selected (\(destinations.count))", systemImage: "paperplane.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destinations.isEmpty || text.count > maxCharacters)

                    Text("Demo mode: no real posts will be sent until account authorization and the Social Hub publishing API are connected.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showingPhotoPicker) {
            LegacyPhotoPicker(images: $photoImages, imageData: $photoData)
                .ignoresSafeArea()
        }
        .onAppear {
            text = savedText
            destinations = Set(savedDestinations.split(separator: ",").compactMap {
                SocialPlatform(rawValue: String($0))
            })
        }
        .onChange(of: text) { newValue in
            savedText = newValue
        }
        .onChange(of: destinations) { newValue in
            savedDestinations = SocialPlatform.allCases
                .filter { newValue.contains($0) }
                .map(\.rawValue)
                .joined(separator: ",")
        }
        .alert("Ready to post?", isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Continue") { showDemoMessage = true }
        } message: {
            Text("You selected \(destinations.count) destination(s). This is a preview; publishing is not connected.")
        }
        .alert("Demo preview", isPresented: $showDemoMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your post draft is saved locally. No post was sent. Live multi-posting will be enabled when the backend is integrated.")
        }
    }
}

/// iOS 15-compatible multi-image picker backed by PHPickerViewController.
private struct LegacyPhotoPicker: UIViewControllerRepresentable {
    @Binding var images: [UIImage]
    @Binding var imageData: [Data]

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 4

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let parent: LegacyPhotoPicker

        init(parent: LegacyPhotoPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)

            let group = DispatchGroup()
            let lock = NSLock()
            var loadedItems: [(index: Int, data: Data, image: UIImage)] = []

            for (index, result) in results.enumerated() {
                group.enter()
                result.itemProvider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, _ in
                    defer { group.leave() }
                    guard let data = data,
                          let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }

                    // Downsample camera originals before retaining them in memory.
                    let options: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 1600
                    ]
                    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return }
                    let image = UIImage(cgImage: cgImage)
                    guard let optimizedData = image.jpegData(compressionQuality: 0.78) else { return }

                    lock.lock()
                    loadedItems.append((index: index, data: optimizedData, image: image))
                    lock.unlock()
                }
            }

            group.notify(queue: .main) {
                let orderedItems = loadedItems.sorted { $0.index < $1.index }
                self.parent.imageData = orderedItems.map { $0.data }
                self.parent.images = orderedItems.map { $0.image }
            }
        }
    }
}
