import ActivityKit
import Foundation

/// Static network identity and changing connection state for the Live Activity.
@available(iOS 16.1, *)
struct WiFiStatusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let isConnected: Bool
        let signalStrength: Int
        let ipAddress: String
    }

    let networkName: String
}
