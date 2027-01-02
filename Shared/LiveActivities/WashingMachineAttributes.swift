import ActivityKit
import Foundation

/// Static identity and state shared by the app and the Live Activity widget.
@available(iOS 16.1, *)
struct WashingMachineAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let isRunning: Bool
        let programName: String
        let remainingSeconds: Int
        let progress: Double
    }

    let machineName: String
    let location: String
}
