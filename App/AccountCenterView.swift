import SwiftUI

struct AccountCenterView: View {
    var body: some View {
        NavigationStack {
            PlaceholderFeatureView(
                title: "我的",
                subtitle: "后续将在这里统一管理洗衣机、校园网的账号与会话。",
                systemImage: "person.crop.circle"
            )
        }
    }
}

