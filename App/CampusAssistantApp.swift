import SwiftUI

@main
struct CampusAssistantApp: App {
    @StateObject private var washingStore = WashingMachineStore()
    @StateObject private var giWiFiStore = GiWiFiStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environmentObject(washingStore)
                .environmentObject(giWiFiStore)
                .onAppear {
                    washingStore.restore()
                    giWiFiStore.restore()
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .background {
                        giWiFiStore.stopAuto()
                    }
                }
        }
    }
}
