import SwiftUI

struct PlaceholderFeatureView: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: systemImage)
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                    Text(title)
                        .font(.title3.bold())
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Text("功能移植将在后续阶段接入")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
        }
        .listStyle(.insetGrouped)
        .appFormBackground()
        .navigationTitle(title)
    }
}
