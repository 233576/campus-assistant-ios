import SwiftUI
import UIKit

struct PlaceholderFeatureView: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.tint)

                Text(title)
                    .font(.title2.bold())

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Text("功能移植将在后续阶段接入")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
        .navigationTitle(title)
    }
}
