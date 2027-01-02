import SwiftUI

struct AppShell: View {
    @EnvironmentObject private var washingStore: WashingMachineStore
    @EnvironmentObject private var giWiFiStore: GiWiFiStore
    @State private var selectedTab: AppTab = .washingMachine

    var body: some View {
        TabView(selection: $selectedTab) {
            WashingMachineRootView()
                .tabItem {
                    Label(AppTab.washingMachine.title, systemImage: AppTab.washingMachine.systemImage)
                }
                .tag(AppTab.washingMachine)

            GiWiFiRootView()
                .tabItem {
                    Label(AppTab.giWiFi.title, systemImage: AppTab.giWiFi.systemImage)
                }
                .tag(AppTab.giWiFi)

            CourseGrabRootView()
                .tabItem {
                    Label(AppTab.courseGrab.title, systemImage: AppTab.courseGrab.systemImage)
                }
                .tag(AppTab.courseGrab)

            AccountCenterView(selectedTab: $selectedTab)
                .tabItem {
                    Label(AppTab.account.title, systemImage: AppTab.account.systemImage)
                }
                .tag(AppTab.account)
        }
        .onAppear {
            washingStore.startClock()
            // 启动刷新由 Store 自己持有任务，不能挂在 SwiftUI .task 上：
            // 视图重建/切换时 .task 会被取消，后续 URLSession 请求会直接得到 -999。
            washingStore.scheduleLaunchRefresh()
            giWiFiStore.scheduleLaunchDetection()
        }
        .onDisappear {
            washingStore.stopClock()
        }
    }
}
