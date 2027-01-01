import Combine
import Foundation
import UIKit
import WechatOpenSDK

enum WeChatPayCallback: Equatable {
    case success
    case cancelled
    case failed(String)

    var message: String {
        switch self {
        case .success:
            return "微信支付已返回成功，正在向服务端确认订单…"
        case .cancelled:
            return "已取消微信支付。"
        case .failed(let message):
            return message
        }
    }
}

/// 官方微信 OpenSDK 的薄封装。
///
/// 客户端只负责把服务端签好名的 App 支付参数交给微信；支付结果始终以服务端
/// `payStatus` 为准，不能仅凭 `PayResp.errCode == 0` 就认定订单已支付。
final class WeChatPayManager: NSObject, ObservableObject, WXApiDelegate {
    static let shared = WeChatPayManager()

    @Published private(set) var callback: WeChatPayCallback?

    private var bootstrapped = false
    private var registeredAppId: String?
    private var registeredUniversalLink: String?

    private override init() {
        super.init()
    }

    /// 在 App 启动时注册构建配置中的正式 AppID。
    func bootstrap() {
        guard !bootstrapped else { return }
        bootstrapped = true
        guard let config = WeChatConfiguration.current else { return }
        _ = register(appId: config.appId, universalLink: config.universalLink)
    }

    /// 原生支付不可用时的原因；返回 nil 表示可以尝试拉起微信。
    func unavailabilityReason(for request: WeChatPayRequest) -> String? {
        guard WXApi.isWXAppInstalled() else {
            return "未安装微信，无法使用微信 App 支付。请安装微信或改用支付宝、余额。"
        }
        guard let config = WeChatConfiguration.current else {
            guard let serverAppId = request.serverAppId else {
                return "服务端未返回可用的微信移动应用 AppID，且当前构建未配置 WECHAT_APP_ID，无法发起原生微信支付。"
            }
            return WeChatConfiguration.isValidAppId(serverAppId)
                ? nil
                : "服务端返回的微信 AppID 格式不正确，无法发起原生微信支付。"
        }
        if let serverAppId = request.serverAppId, serverAppId != config.appId {
            // 以服务端支付参数中的 AppID 为准，但这次注册不匹配本包配置的回跳域名。
            return nil
        }
        return nil
    }

    /// 发起 `PayReq`。返回 nil 表示请求已经交给 OpenSDK；错误文本表示立即失败。
    func send(_ request: WeChatPayRequest) -> String? {
        if let reason = unavailabilityReason(for: request) { return reason }

        let config = WeChatConfiguration.current
        let appId = request.serverAppId ?? config?.appId
        guard let appId = appId, WeChatConfiguration.isValidAppId(appId) else {
            return "服务端未提供可用的微信移动应用 AppID，无法发起原生微信支付。"
        }
        let universalLink: String
        if let config = config, config.appId == appId {
            universalLink = config.universalLink
        } else {
            // 服务端 AppID 与本包配置不一致或本包未配置时，尽量完成拉起；
            // 回跳可能不能直达本 App，用户需手动返回并点“我付好了，查状态”。
            universalLink = WeChatConfiguration.fallbackUniversalLink
        }
        guard register(appId: appId, universalLink: universalLink) else {
            return "微信 OpenSDK 注册失败：请确认微信开放平台已为该 AppID 登记当前 Bundle ID 和 Universal Link。"
        }

        let req = PayReq()
        // PayReq.openID 是实际随请求发给微信的 AppID；漏填时微信会报
        // “商户传入的appid参数不正确”，即使 registerApp 使用的 AppID 正确。
        req.openID = appId
        req.partnerId = request.partnerId
        req.prepayId = request.prepayId
        req.nonceStr = request.nonceStr
        req.timeStamp = request.timeStamp
        req.package = request.package
        req.sign = request.sign

        WXApi.send(req) { [weak self] ok in
            guard !ok else { return }
            DispatchQueue.main.async {
                self?.callback = .failed("微信没有接受本次支付请求，请稍后重试或改用其他支付方式。")
            }
        }
        return nil
    }

    @discardableResult
    func handleOpen(url: URL) -> Bool {
        WXApi.handleOpen(url, delegate: self)
    }

    @discardableResult
    func handleOpenUniversalLink(_ userActivity: NSUserActivity) -> Bool {
        WXApi.handleOpenUniversalLink(userActivity, delegate: self)
    }

    func consumeCallback() {
        callback = nil
    }

    // MARK: - WXApiDelegate

    func onResp(_ resp: BaseResp) {
        guard let payResp = resp as? PayResp else { return }
        let result: WeChatPayCallback
        switch payResp.errCode {
        case 0:
            result = .success
        case -2:
            result = .cancelled
        case -1:
            result = .failed("微信支付失败，请稍后重试。")
        case -3:
            result = .failed("微信没有接收本次支付请求。")
        case -4:
            result = .failed("微信拒绝了本次支付请求。")
        case -5:
            result = .failed("当前微信版本不支持本次支付。")
        default:
            result = .failed("微信支付返回错误（\(payResp.errCode)）。")
        }
        DispatchQueue.main.async { [weak self] in
            self?.callback = result
        }
    }

    // MARK: - Registration

    @discardableResult
    private func register(appId: String, universalLink: String) -> Bool {
        guard WeChatConfiguration.isValidAppId(appId) else { return false }
        let linkIsUsable = universalLink == WeChatConfiguration.fallbackUniversalLink
            || (WeChatConfiguration.isValidUniversalLink(universalLink) && universalLink.hasPrefix("https://"))
        guard linkIsUsable else { return false }
        if registeredAppId == appId, registeredUniversalLink == universalLink {
            return true
        }
        var ok = WXApi.registerApp(appId, universalLink: universalLink)
        var actualLink = universalLink
        if !ok, universalLink != WeChatConfiguration.fallbackUniversalLink {
            // 仓库 Variables 配错关联域名时，再尝试官方客户端使用的 Host；
            // 是否能够回跳仍取决于开放平台登记与 AASA，失败会在支付回调处提示。
            actualLink = WeChatConfiguration.fallbackUniversalLink
            ok = WXApi.registerApp(appId, universalLink: actualLink)
        }
        if ok {
            registeredAppId = appId
            registeredUniversalLink = actualLink
        }
        return ok
    }
}
