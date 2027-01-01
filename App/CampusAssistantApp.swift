import SwiftUI

@main
struct CampusAssistantApp: App {
    @StateObject private var washingStore = WashingMachineStore()

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environmentObject(washingStore)
                .onAppear {
                    washingStore.restore()
                }
        }
    }
}
