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

            AccountCenterView(selectedTab: $selectedTab)
                .tabItem {
                    Label(AppTab.account.title, systemImage: AppTab.account.systemImage)
                }
                .tag(AppTab.account)
        }
        .preferredColorScheme(.dark)
        .task {
            await washingStore.autoDetectOnLaunch()
        }
        .task {
            await giWiFiStore.autoDetectOnLaunch()
        }
        .onAppear {
            washingStore.startClock()
        }
        .onDisappear {
            washingStore.stopClock()
        }
    }
}
