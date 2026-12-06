import SwiftUI
import PhotosUI
import UIKit
import ImageIO

struct ComposerView: View {
    @AppStorage("socialhub.draft.text") private var savedText = ""
    @AppStorage("socialhub.draft.destinations") private var savedDestinations = "Instagram,Facebook"
    @AppStorage("socialhub.draft.photos") private var savedPhotos = ""
    @AppStorage("socialhub.demo.connected") private var connectedRaw = ""
    @State private var text = ""
    @State private var destinations: Set<SocialPlatform> = [.instagram, .facebook]
    @State private var photoData: [Data] = []
    @State private var photoImages: [UIImage] = []
    @State private var showingPhotoPicker = false
    @State private var showConfirm = false
    @State private var showDemoMessage = false
    @State private var demoMessage = ""
    private let maxCharacters = 5000

    private var connected: Set<String> {
        Set(connectedRaw.split(separator: ",").map(String.init))
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Create a post").font(.title2.bold())
                        Text("Write your message, attach photos, and save a reusable draft. Mega Posting remains a preview-only feature.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your message").font(.headline)
                        TextEditor(text: $text)
                            .frame(minHeight: 160)
                            .padding(8)
                            .background(Color(UIColor.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .accessibilityLabel("Post message")

                        HStack {
                            Text("\(text.count) / \(maxCharacters)")
                                .foregroundColor(.secondary)
                            Spacer()
                            if text.count > maxCharacters {
                                Text("Limit exceeded").foregroundColor(.red)
                            }
                        }
                        .font(.caption)

                        Button {
                            showingPhotoPicker = true
                        } label: {
                            Label("Add photos (\(photoImages.count)/4)", systemImage: "photo.on.rectangle.angled")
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
                                                        .foregroundColor(.white)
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
                        Text("Demo-connected destinations are marked below. All destinations can be selected for a preview.")
                            .font(.caption)
                            .foregroundColor(.secondary)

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
                                        .foregroundColor(platform.tint)
                                        .frame(width: 38, height: 38)
                                        .background(platform.tint.opacity(0.12))
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(platform.rawValue)
                                            .foregroundColor(.primary)
                                            .font(.body.weight(.medium))
                                        Text(connected.contains(platform.rawValue) ? "Demo connected" : "Not connected")
                                            .foregroundColor(connected.contains(platform.rawValue) ? .green : .secondary)
                                            .font(.caption)
                                    }
                                    Spacer()
                                    Image(systemName: destinations.contains(platform) ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(destinations.contains(platform) ? .indigo : .secondary)
                                        .font(.title3)
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                    HStack(spacing: 12) {
                        Button("Save draft") {
                            persistDraft()
                            demoMessage = "Your draft is saved on this iPhone."
                            showDemoMessage = true
                        }
                        .buttonStyle(.bordered)

                        Button("Clear") {
                            text = ""
                            photoData.removeAll()
                            photoImages.removeAll()
                            savedPhotos = ""
                            destinations = [.instagram, .facebook]
                            persistDraft()
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        persistDraft()
                        showConfirm = true
                    } label: {
                        Label("Preview post to selected (\(destinations.count))", systemImage: "paperplane.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .disabled((text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photoData.isEmpty) || destinations.isEmpty || text.count > maxCharacters)

                    Text("Your draft, selected destinations, and attached photos are saved locally on this iPhone. Mega Posting is preview-only; nothing is sent to social networks.")
                        .font(.caption)
                        .foregroundColor(.secondary)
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
            let restoredPhotos = savedPhotos.split(separator: "|").compactMap { Data(base64Encoded: String($0)) }
            photoData = restoredPhotos
            photoImages = restoredPhotos.compactMap { UIImage(data: $0) }
        }
        .onChange(of: text) { _ in persistDraft() }
        .onChange(of: destinations) { _ in persistDraft() }
        .onChange(of: photoData) { _ in persistDraft() }
        .alert("Ready to preview?", isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Run demo") { runDemo() }
        } message: {
            Text("This will add a simulated activity entry for \(destinations.count) destination(s). No real post will be sent.")
        }
        .alert("Social Hub", isPresented: $showDemoMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(demoMessage)
        }
    }

    private func persistDraft() {
        savedText = text
        savedDestinations = SocialPlatform.allCases
            .filter { destinations.contains($0) }
            .map(\.rawValue)
            .joined(separator: ",")
        savedPhotos = photoData.map { $0.base64EncodedString() }.joined(separator: "|")
    }

    private func runDemo() {
        let item = DemoActivityItem(
            date: Date(),
            messagePreview: text.trimmingCharacters(in: .whitespacesAndNewlines),
            destinations: SocialPlatform.allCases.filter { destinations.contains($0) }.map(\.rawValue),
            photoCount: photoData.count
        )
        var history = DemoActivityItem.loadAll()
        history.insert(item, at: 0)
        DemoActivityItem.saveAll(Array(history.prefix(100)))
        demoMessage = "Demo completed for \(destinations.count) selected destination(s). Your activity history has been updated. Nothing was published."
        showDemoMessage = true
    }
}

/// Local-only activity records used by the non-publishing preview build.
struct DemoActivityItem: Codable, Identifiable {
    let id: UUID
    let date: Date
    let messagePreview: String
    let destinations: [String]
    let photoCount: Int

    init(date: Date, messagePreview: String, destinations: [String], photoCount: Int) {
        self.id = UUID()
        self.date = date
        self.messagePreview = messagePreview
        self.destinations = destinations
        self.photoCount = photoCount
    }

    static func loadAll() -> [DemoActivityItem] {
        guard let data = UserDefaults.standard.data(forKey: "socialhub.demo.activity"),
              let items = try? JSONDecoder().decode([DemoActivityItem].self, from: data) else { return [] }
        return items
    }

    static func saveAll(_ items: [DemoActivityItem]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: "socialhub.demo.activity")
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

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let parent: LegacyPhotoPicker
        init(parent: LegacyPhotoPicker) { self.parent = parent }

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
