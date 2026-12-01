import SwiftUI

struct ComposerView: View {
    @State private var draft = PostDraft()
    @State private var showPreview = false
    @State private var didTapPublish = false
    private let maxCharacters = 5000

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("One post, many platforms").font(.title2.bold())
                        Spacer()
                        Image(systemName: "paperplane.fill").foregroundStyle(.indigo)
                    }
                    Text("Write it once, select every destination, and publish with one button.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your message").font(.headline)
                        TextEditor(text: $draft.text).frame(minHeight: 170).padding(6).scrollContentBackground(.hidden).background(Color(uiColor: .secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 14))
                        HStack { Text("\(draft.text.count) / \(maxCharacters)").foregroundStyle(.secondary); Spacer(); if draft.text.count > maxCharacters { Text("Too long").foregroundStyle(.red) } }
                            .font(.caption)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Post to").font(.headline)
                            Spacer()
                            Button("Select all") { draft.destinations = Set(SocialPlatform.allCases) }.font(.subheadline)
                        }
                        ForEach(SocialPlatform.allCases) { platform in
                            Button {
                                if draft.destinations.contains(platform) { draft.destinations.remove(platform) }
                                else { draft.destinations.insert(platform) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: platform.symbol).foregroundStyle(platform.tint).frame(width: 36, height: 36).background(platform.tint.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 10))
                                    Text(platform.rawValue).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: draft.destinations.contains(platform) ? "checkmark.circle.fill" : "circle").foregroundStyle(draft.destinations.contains(platform) ? .indigo : .secondary).font(.title3)
                                }.padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }.padding().background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 18))
                    Button { showPreview = true } label: {
                        Label("Post to selected (\(draft.destinations.count))", systemImage: "paperplane.fill").frame(maxWidth: .infinity).padding()
                    }.buttonStyle(.borderedProminent).tint(.indigo).disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.destinations.isEmpty || draft.text.count > maxCharacters)
                    Text("Publishing is in demo mode until platform API/backend connections are configured. This button will not send real posts yet.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding()
            }.navigationTitle("Create").navigationBarTitleDisplayMode(.inline)
                .alert("Ready to publish?", isPresented: $showPreview) {
                    Button("Cancel", role: .cancel) {}
                    Button("Preview action") { didTapPublish = true }
                } message: {
                    Text("Your post is queued for \(draft.destinations.count) selected destination(s). Live posting is not enabled in this build.")
                }
                .alert("Demo only", isPresented: $didTapPublish) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("No posts were sent. The one-click multi-post flow is laid out and ready for real integrations.")
                }
        }
    }
}
