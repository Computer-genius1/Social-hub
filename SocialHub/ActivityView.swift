import SwiftUI

struct ActivityView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(.indigo)
                        .frame(width: 76, height: 76)
                        .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                    VStack(spacing: 7) {
                        Text("Your activity starts here")
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("When publishing is connected, this is where you'll find post history, delivery updates, and retry options for individual platforms.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 10) {
                        Label("Post history", systemImage: "text.alignleft")
                        Spacer()
                        Image(systemName: "lock.fill").foregroundStyle(.tertiary)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(15)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))

                    HStack(spacing: 10) {
                        Label("Delivery status", systemImage: "checkmark.circle")
                        Spacer()
                        Image(systemName: "lock.fill").foregroundStyle(.tertiary)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(15)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
                }
                .padding(24)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity, minHeight: 430)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Activity")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
