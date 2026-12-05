import SwiftUI

struct ActivityView: View {
    var body: some View {
        NavigationView {
            VStack(spacing: 14) {
                Image(systemName: "bell.badge")
                    .font(.system(size: 48))
                    .foregroundStyle(.indigo)
                Text("No activity yet").font(.title2.bold())
                Text("Publishing history, delivery status, and retry options will appear here when your accounts and publishing service are connected.")
                    .multilineTextAlignment(.center)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Activity")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
