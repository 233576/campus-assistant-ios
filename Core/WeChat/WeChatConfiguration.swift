import Foundation

/// 微信开放平台移动应用的构建配置。
///
/// 小程序 AppID 不能用于 App 支付。这里只接受 `wx` 开头、总长 18 位的移动应用 AppID。
struct WeChatConfiguration: Equatable {
    static let placeholderAppId = "wx0000000000000000"
    static let placeholderHost = "example.invalid"

    /// 从胖乖生活官方 Android 客户端提取的移动应用 AppID。
    static let officialCompatibilityAppId = "wxfe32bf17aed1de7a"

    /// OpenSDK 的注册参数；没有本应用自己可用的关联域名时，只能尝试用官方 Host。
    static let fallbackUniversalLink = "https://h5.qiekj.com/"

    let appId: String
    let universalLink: String

    var usesOfficialCompatibilityAppId: Bool {
        appId == Self.officialCompatibilityAppId
    }

    static var current: WeChatConfiguration? {
        guard let appId = Bundle.main.object(forInfoDictionaryKey: "WeChatAppID") as? String,
              let link = Bundle.main.object(forInfoDictionaryKey: "WeChatUniversalLink") as? String,
              isValidAppId(appId),
              isValidUniversalLink(link) else {
            return nil
        }
        return WeChatConfiguration(appId: appId, universalLink: link)
    }

    static func isValidAppId(_ value: String) -> Bool {
        guard value.count == 18,
              value.hasPrefix("wx"),
              value != placeholderAppId else { return false }
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        return value.dropFirst(2).allSatisfy { allowed.contains($0) }
    }

    static func isValidUniversalLink(_ value: String) -> Bool {
        guard let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty,
              host.lowercased() != placeholderHost else {
            return false
        }
        return true
    }
}
