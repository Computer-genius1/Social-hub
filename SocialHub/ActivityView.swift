import SwiftUI

struct ActivityView: View {
    @AppStorage("socialhub.incognito") private var incognito = false
    @State private var items = DemoActivityItem.loadAll()

    var body: some View {
        NavigationView {
            Group {
                if incognito {
                    VStack(spacing: 14) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("Incognito Mode").font(.title2.bold())
                        Text("Your demo activity is hidden while Incognito Mode is enabled. Turn it off in Settings to view your history.")
                            .multilineTextAlignment(.center)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if items.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 48))
                            .foregroundColor(.indigo)
                        Text("No activity yet").font(.title2.bold())
                        Text("Your demo publishing history will appear here after you run a preview post.")
                            .multilineTextAlignment(.center)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        Section {
                            ForEach(items) { item in
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack {
                                        Label("Demo completed", systemImage: "checkmark.circle.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.green)
                                        Spacer()
                                        Text(item.date, style: .date)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Text(item.messagePreview.isEmpty ? "Photo post" : item.messagePreview)
                                        .font(.body)
                                        .lineLimit(3)
                                    Text(item.destinations.joined(separator: " · "))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text("Simulation only — nothing was published")
                                        .font(.caption2.weight(.medium))
                                        .foregroundColor(.orange)
                                }
                                .padding(.vertical, 5)
                            }
                            .onDelete(perform: deleteItems)
                        } header: {
                            Text("Preview history")
                        }
                    }
                }
            }
            .navigationTitle("Activity")
            .toolbar {
                if !items.isEmpty && !incognito {
                    EditButton()
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear(perform: reload)
        .onChange(of: incognito) { _ in reload() }
    }

    private func reload() {
        items = DemoActivityItem.loadAll()
    }

    private func deleteItems(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        DemoActivityItem.saveAll(items)
    }
}
