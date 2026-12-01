import SwiftUI
import PhotosUI

struct ComposerView: View {
    @AppStorage("socialhub.draft.text") private var savedText = ""
    @AppStorage("socialhub.draft.destinations") private var savedDestinations = "Instagram,Facebook"
    @State private var text = ""
    @State private var destinations: Set<SocialPlatform> = [.instagram, .facebook]
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var photoData: [Data] = []
    @State private var photoImages: [UIImage] = []
    @State private var showConfirm = false
    @State private var showDemoMessage = false
    private let maxCharacters = 5000

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("One post, many platforms").font(.title2.bold())
                        Text("Create once, choose your destinations, and share with one tap.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your message").font(.headline)
                        TextEditor(text: $text)
                            .frame(minHeight: 160)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .accessibilityLabel("Post message")
                        HStack {
                            Text("\(text.count) / \(maxCharacters)").foregroundStyle(.secondary)
                            Spacer()
                            if text.count > maxCharacters { Text("Limit exceeded").foregroundStyle(.red) }
                        }.font(.caption)
                        PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 10, matching: .images) {
                            Label("Add photos", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline.weight(.medium))
                        }
                        if !photoImages.isEmpty {
                            ScrollView(.horizontal) {
                                HStack(spacing: 10) {
                                    ForEach(photoImages.indices, id: \.self) { i in
                                        Image(uiImage: photoImages[i]).resizable().scaledToFill()
                                            .frame(width: 90, height: 90).clipShape(RoundedRectangle(cornerRadius: 12))
                                            .overlay(alignment: .topTrailing) {
                                                Button { photoImages.remove(at: i); photoData.remove(at: i) } label: {
                                                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                                        .foregroundStyle(.white, .black.opacity(0.65))
                                                }.padding(5)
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
                                if destinations.count == SocialPlatform.allCases.count { destinations.removeAll() }
                                else { destinations = Set(SocialPlatform.allCases) }
                            }.font(.subheadline)
                        }
                        Text("Select every account where you want this content to go.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(SocialPlatform.allCases) { platform in
                            Button {
                                if destinations.contains(platform) { destinations.remove(platform) }
                                else { destinations.insert(platform) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: platform.symbol).foregroundStyle(platform.tint)
                                        .frame(width: 38, height: 38).background(platform.tint.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 11))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(platform.rawValue).foregroundStyle(.primary).font(.body.weight(.medium))
                                        Text("Not connected yet").foregroundStyle(.secondary).font(.caption)
                                    }
                                    Spacer()
                                    Image(systemName: destinations.contains(platform) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(destinations.contains(platform) ? .indigo : .secondary).font(.title3)
                                }.contentShape(Rectangle()).padding(.vertical, 3)
                            }.buttonStyle(.plain)
                        }
                    }.padding().background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 18))
                    Button { showConfirm = true } label: {
                        Label("Post to selected (\(destinations.count))", systemImage: "paperplane.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding()
                    }.buttonStyle(.borderedProminent).tint(.indigo)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destinations.isEmpty || text.count > maxCharacters)
                    Text("Demo mode: no real posts will be sent until account authorization and the Social Hub publishing API are connected.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding()
            }.navigationTitle("Create").navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            text = savedText
            destinations = Set(savedDestinations.split(separator: ",").compactMap { SocialPlatform(rawValue: String($0)) })
        }
        .onChange(of: text) { newValue in savedText = newValue }
        .onChange(of: destinations) { newValue in savedDestinations = SocialPlatform.allCases.filter { newValue.contains($0) }.map(\.rawValue).joined(separator: ",") }
        .onChange(of: selectedPhotos) { items in
            Task {
                var newData: [Data] = []
                var newImages: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        newData.append(data)
                        newImages.append(image)
                    }
                }
                await MainActor.run { photoData = newData; photoImages = newImages }
            }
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
