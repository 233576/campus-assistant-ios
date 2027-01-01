import SwiftUI

struct GiWiFiRootView: View {
    var body: some View {
        NavigationStack {
            PlaceholderFeatureView(
                title: "校园网",
                subtitle: "Portal 认证、账号管理和设备档案将在第五阶段接入。",
                systemImage: "wifi"
            )
        }
    }
}

