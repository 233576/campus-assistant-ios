import SwiftUI

struct WashingMachineRootView: View {
    var body: some View {
        NavigationStack {
            PlaceholderFeatureView(
                title: "洗衣机",
                subtitle: "短信登录、扫码下单和订单管理将在第四阶段接入。",
                systemImage: "drop"
            )
        }
    }
}

