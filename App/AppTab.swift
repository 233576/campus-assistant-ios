import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case washingMachine
    case giWiFi
    case account

    var id: String { rawValue }

    var title: String {
        switch self {
        case .washingMachine:
            return "洗衣机"
        case .giWiFi:
            return "校园网"
        case .account:
            return "我的"
        }
    }

    var systemImage: String {
        switch self {
        case .washingMachine:
            return "drop"
        case .giWiFi:
            return "wifi"
        case .account:
            return "person.crop.circle"
        }
    }
}

