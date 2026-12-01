import SwiftUI

struct ActivityView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("No activity yet", systemImage: "bell.badge", description: Text("Publishing history and platform status will appear here once connected."))
                .navigationTitle("Activity")
        }
    }
}
