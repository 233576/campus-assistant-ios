import SwiftUI
import UIKit

@main
struct CampusAssistantApp: App {
    @StateObject private var washingStore = WashingMachineStore()
    @StateObject private var giWiFiStore = GiWiFiStore()
    @StateObject private var weChatPay = WeChatPayManager.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environmentObject(washingStore)
                .environmentObject(giWiFiStore)
                .environmentObject(weChatPay)
                .preferredColorScheme(.light)
                .tint(AppPalette.accent)
                .onAppear {
                    washingStore.restore()
                    giWiFiStore.restore()
                    weChatPay.bootstrap()
                }
                .onOpenURL { url in
                    _ = weChatPay.handleOpen(url: url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    _ = weChatPay.handleOpenUniversalLink(activity)
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .background {
                        giWiFiStore.stopAuto()
                    }
                    if phase == .active, washingStore.pending != nil {
                        Task {
                            _ = await washingStore.checkPendingPayment()
                        }
                    }
                }
        }
    }
}
