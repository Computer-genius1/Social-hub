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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("One message. More reach.")
                            .font(.title2.weight(.bold))
                        Text("Create your post, then choose every platform where you'd like to share it.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 13) {
                        HStack {
                            Label("Your post", systemImage: "text.alignleft")
                                .font(.headline)
                            Spacer()
                            Text("\(text.count) / \(maxCharacters)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(text.count > maxCharacters ? .red : .secondary)
                        }

                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("What's on your mind?")
                                    .font(.body)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 16)
                            }
                            TextEditor(text: $text)
                                .frame(minHeight: 150)
                                .padding(5)
                                .scrollContentBackground(.hidden)
                                .accessibilityLabel("Post message")
                        }
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary, lineWidth: 1))

                        PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 10, matching: .images) {
                            Label("Add photos", systemImage: "photo.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.indigo)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
                        }

                        if !photoImages.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(photoImages.indices, id: \.self) { i in
                                        Image(uiImage: photoImages[i])
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 88, height: 88)
                                            .clipShape(RoundedRectangle(cornerRadius: 13))
                                            .overlay(alignment: .topTrailing) {
                                                Button {
                                                    photoImages.remove(at: i)
                                                    photoData.remove(at: i)
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .symbolRenderingMode(.palette)
                                                        .foregroundStyle(.white, .black.opacity(0.7))
                                                        .font(.title3)
                                                }
                                                .padding(5)
                                                .accessibilityLabel("Remove photo")
                                            }
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 13) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Share to")
                                .font(.headline)
                            Spacer()
                            Button(destinations.count == SocialPlatform.allCases.count ? "Clear all" : "Select all") {
                                if destinations.count == SocialPlatform.allCases.count {
                                    destinations.removeAll()
                                } else {
                                    destinations = Set(SocialPlatform.allCases)
                                }
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.indigo)
                        }
                        Text("Choose one or more destinations.")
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
                                        .font(.headline)
                                        .foregroundStyle(platform.tint)
                                        .frame(width: 40, height: 40)
                                        .background(platform.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(platform.rawValue)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("Account not connected")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: destinations.contains(platform) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(destinations.contains(platform) ? .indigo : .tertiary)
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                            if platform != SocialPlatform.allCases.last {
                                Divider().padding(.leading, 52)
                            }
                        }
                    }
                    .padding(16)
                    .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))

                    Button { showConfirm = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "paperplane.fill")
                            Text("Post to selected (\(destinations.count))")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .foregroundStyle(.white)
                        .background(
                            LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destinations.isEmpty || text.count > maxCharacters)
                    .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destinations.isEmpty || text.count > maxCharacters ? 0.45 : 1)

                    Label("Preview mode · Nothing will be published yet", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.large)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            text = savedText
            destinations = Set(savedDestinations.split(separator: ",").compactMap { SocialPlatform(rawValue: String($0)) })
        }
        .onChange(of: text) { newValue in savedText = newValue }
        .onChange(of: destinations) { newValue in
            savedDestinations = SocialPlatform.allCases.filter { newValue.contains($0) }.map(\.rawValue).joined(separator: ",")
        }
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
                await MainActor.run {
                    photoData = newData
                    photoImages = newImages
                }
            }
        }
        .alert("Ready to post?", isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Continue") { showDemoMessage = true }
        } message: {
            Text("You selected \(destinations.count) destination(s). This is a preview; publishing is not connected.")
        }
        .alert("Preview only", isPresented: $showDemoMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your draft is saved on this device. No post was sent. Live multi-posting will be enabled when the backend is integrated.")
        }
    }
}
