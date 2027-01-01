import SwiftUI

struct WashingMachineRootView: View {
    var body: some View {
        NavigationStack {
            LaundryView()
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        NavigationLink {
                            WashingOrdersView()
                        } label: {
                            Image(systemName: "list.bullet.rectangle.portrait")
                        }
                        .accessibilityLabel("洗衣机订单")

                        NavigationLink {
                            WashingLogView()
                        } label: {
                            Image(systemName: "text.alignleft")
                        }
                        .accessibilityLabel("洗衣机日志")

                        NavigationLink {
                            WashingSettingsView()
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("洗衣机设置")
                    }
                }
        }
    }
}
