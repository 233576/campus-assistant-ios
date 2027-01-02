import Foundation
import UIKit

/// 胖乖生活（userapi.qiekj.com）洗衣机协议常量与签名。
///
/// sign = SHA256("appSecret=..&channel=..&timestamp=..&token=..&version=..&<path>")
enum PGProtocol {
    static let base = "https://userapi.qiekj.com"
    static let appSecret = "nFU9pbG8YQoAe1kFh+E7eyrdlSLglwEJeA0wwHB1j5o="
    static let appVersion = "1.143.0"
    static let versionCode = "290"
    static let pkg = "com.qiekj.user"
    static let channel = "android_app"

    /// 洗衣机分类码：`/goods/latestUsed` 只认这个值。
    static let categoryCode = "wash"

    /// 洗衣机支持的渠道：2 余额（`/pay/unify/pay` 直接扣）、13 支付宝、32 微信。
    /// 具体这台机器开了哪些，看 `/pay/ticket/getAvailablePayTypeList`。
    static let payTypeWallet = 2
    static let payTypeAlipay = 13
    // 官方胖乖 iOS 1.0.19：PaySheet 只在 payType == 32 时构造 WXApiObject.PayReq，
    // PGProtocol.payTitle 也把 32 识别为“微信支付”。31 是另一条兼容/JSAPI 渠道，
    // 只在 32 取不到支付串时兜底，不能拿它的参数直接发原生 PayReq。
    static let payTypeWeChat = 32
    static let payTypeWeChatLegacy = 31
    /// 胖乖小程序 AppID（抓自 h5.qiekj.com/skip 的 JSAPI 签名）。
    /// 微信 prepayParam 里不带 appid，拉起 weixin://wap/pay 时必须补上，
    /// 否则微信会报「商户传入的 appid 参数不正确」。
    static let wechatMiniAppId = "wxd1eab8ed00ec3c5b"

    static func payTitle(_ payType: Int) -> String {
        switch payType {
        case payTypeWeChat, payTypeWeChatLegacy: return "微信支付"
        case payTypeAlipay, 15: return "支付宝"
        case payTypeWallet: return "余额支付"
        default: return "支付方式 \(payType)"
        }
    }

    /// 支付串藏在 `data` 的哪一层都可能，整棵 JSON 树翻一遍找最像支付串的那个值。
    static let payParamKeys = [
        "prepayParam", "payParam", "payParams", "payInfo", "payInfoStr", "payInfoJson",
        "orderString", "orderStr", "prepayString", "payParamStr", "payData", "payContent",
        "mweb_url", "mwebUrl", "h5_url", "h5Url", "code_url", "codeUrl", "payUrl", "pay_url"
    ]

    static func deepPayParam(in object: Any?) -> String {
        guard let object = object else { return "" }
        if let text = object as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "111111" else { return "" }
            return trimmed
        }
        if let array = object as? [Any] {
            for element in array {
                let found = deepPayParam(in: element)
                if !found.isEmpty { return found }
            }
            return ""
        }
        guard let dict = object as? [String: Any] else { return "" }
        for key in payParamKeys {
            if let value = dict[key] {
                let found = deepPayParam(in: value)
                if !found.isEmpty { return found }
            }
        }
        for (_, value) in dict {
            if value is [String: Any] || value is [Any] {
                let found = deepPayParam(in: value)
                if !found.isEmpty { return found }
            }
        }
        return ""
    }

    /// 一条支付串要怎么交给对应 App：可能是服务端原样返回的 scheme、H5 地址、扫码串，
    /// 也可能是只能交给微信 OpenSDK 的原生/JSAPI 参数。
    /// 对小程序 JSAPI 参数保留一个手动生成/复制的 `weixin://wap/pay` 兼容入口：
    /// 这是按胖乖 Android 客户端做法移植的尽力回退，并不保证微信验签成功。
    struct PayHandoff {
        var schemes: [URL] = []
        var web: URL?
        var qr: String?
        var isWechatAppParam = false
        var note: String = ""

        var canOpen: Bool { !schemes.isEmpty || web != nil }
        var showQR: Bool { !(qr ?? "").isEmpty }
    }

    /// 支付串可能是 JSON，也可能是 `k=v&k=v` 拼串，统一拍平成字典。
    static func payFields(_ raw: String) -> [String: String] {
        if let object = jsonObject(raw) {
            var out: [String: String] = [:]
            for (key, value) in object {
                if let text = value as? String, !text.isEmpty {
                    out[key] = text
                } else if let number = value as? NSNumber {
                    out[key] = number.stringValue
                }
            }
            if !out.isEmpty { return out }
        }
        var out: [String: String] = [:]
        for pair in raw.components(separatedBy: CharacterSet(charactersIn: "&;,")) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: " \"{}"))
            guard !key.isEmpty, key.count < 40 else { continue }
            let value = String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "\"{} "))
            out[key] = value.removingPercentEncoding ?? value
        }
        return out
    }

    static func firstValue(_ fields: [String: String], _ keys: [String]) -> String {
        for key in keys {
            if let value = fields[key], !value.isEmpty { return value }
        }
        // 微信/支付宝大小写不统一，兜底做一次忽略大小写匹配
        let lowered = keys.map { $0.lowercased() }
        for (key, value) in fields where lowered.contains(key.lowercased()) {
            if !value.isEmpty { return value }
        }
        return ""
    }

    /// JSAPI 支付串缺少 appid 时按胖乖 1.0.22 的兼容逻辑补上小程序 AppID。
    /// 服务端已经给出的 appid 原样保留，不替换成别的移动应用 AppID。
    static func effectiveWechatAppId(_ detected: String) -> String {
        let value = detected.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? wechatMiniAppId : value
    }

    static func needsWechatAppIdRepair(_ fields: [String: String]) -> Bool {
        firstValue(fields, ["appid", "appId", "app_id"]).isEmpty
    }

    private static func wechatWapURL(_ fields: [String: String]) -> URL? {
        let query = fields.keys.sorted().compactMap { key -> String? in
            guard let value = fields[key], !value.isEmpty else { return nil }
            return "\(key)=\(SecureDigest.formEncode(value))"
        }.joined(separator: "&")
        guard !query.isEmpty else { return nil }
        return URL(string: "weixin://wap/pay?" + query)
    }

    /// 按胖乖 1.0.21/1.0.22 的实现生成 `weixin://wap/pay` 候选（不是 OpenSDK `PayReq`）。
    /// 服务端原样给出的 `weixin://`/`wxp://` 链接优先保留；否则依次尝试：
    /// 1) 带 signType 的 JSAPI 形态；2) 不带 signType 的 JSAPI 形态；
    /// 3) 带 partnerid 和 signType 的 App 支付形态；4) 不带 appid 的兜底形态。
    /// 缺少 appid 的支付串使用胖乖小程序 AppID；服务端已给出的 appid 原样保留。
    static func wechatSchemes(_ fields: [String: String]) -> [URL] {
        let originalKeys = ["weixinUrl", "weixin_url", "wxpayUrl", "wxpay_url",
                            "weixin", "scheme", "payScheme", "pay_scheme",
                            "payUrl", "pay_url", "url", "link"]
        var result: [URL] = []
        for key in originalKeys {
            guard let value = fields[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  isWeChatScheme(value), let url = URL(string: value),
                  !result.contains(url) else { continue }
            result.append(url)
        }

        let package = firstValue(fields, ["package", "packageValue"])
        var prepay = firstValue(fields, ["prepayid", "prepayId", "prepay_id"])
        if prepay.isEmpty, package.lowercased().hasPrefix("prepay_id=") {
            prepay = String(package.dropFirst("prepay_id=".count))
        }
        let sign = firstValue(fields, ["sign", "paySign", "pay_sign"])
        guard !prepay.isEmpty, !sign.isEmpty else { return result }

        let appid = effectiveWechatAppId(firstValue(fields, ["appid", "appId", "app_id"]))
        let nonce = firstValue(fields, ["noncestr", "nonceStr", "nonce_str"])
        let stamp = firstValue(fields, ["timestamp", "timeStamp", "time_stamp"])
        let partner = firstValue(fields, ["partnerid", "partnerId", "mch_id"])
        let signType = firstValue(fields, ["signType", "sign_type"])

        let fallbackPackage = package.isEmpty ? "Sign=WXPay" : package
        let variants: [[String: String]] = [
            [
                "appid": appid,
                "noncestr": nonce,
                "package": fallbackPackage,
                "prepayid": prepay,
                "timestamp": stamp,
                "sign": sign,
                "signType": signType
            ],
            [
                "appid": appid,
                "noncestr": nonce,
                "package": package,
                "prepayid": prepay,
                "timestamp": stamp,
                "sign": sign
            ],
            [
                "appid": appid,
                "noncestr": nonce,
                "package": fallbackPackage,
                "partnerid": partner,
                "prepayid": prepay,
                "timestamp": stamp,
                "sign": sign,
                "signType": signType
            ],
            [
                "prepayid": prepay,
                "package": fallbackPackage,
                "noncestr": nonce,
                "timestamp": stamp,
                "sign": sign
            ]
        ]

        for variant in variants {
            guard let url = wechatWapURL(variant), !result.contains(url) else { continue }
            result.append(url)
        }
        return result
    }

    static func isWeChatScheme(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.hasPrefix("weixin://") || lower.hasPrefix("wxp://")
    }

    static func isHTTPURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// 识别 `PayReq`/小程序 `requestPayment` 这一类只能交给微信客户端 SDK 的参数。
    static func looksLikeWeChatAppParam(_ fields: [String: String]) -> Bool {
        let package = firstValue(fields, ["package", "packageValue"])
        let prepay = firstValue(fields, ["prepayid", "prepayId", "prepay_id"])
        let hasPrepay = !prepay.isEmpty || package.lowercased().hasPrefix("prepay_id=")
        guard hasPrepay else { return false }
        let identity = firstValue(fields, ["appid", "appId", "app_id", "partnerid", "partnerId"])
        let sign = firstValue(fields, ["sign", "paySign", "pay_sign"])
        return !identity.isEmpty || !sign.isEmpty
    }

    /// 支付面板「生成微信支付链接」按钮使用：优先服务端真实 H5/二维码链接，
    /// 其次用 App/JSAPI 参数生成补齐默认小程序 AppID 的 `weixin://wap/pay` 兼容链接。
    /// 返回空串表示当前支付串不含可生成的微信支付链接。
    static func wechatPaymentLink(param: String) -> String {
        let raw = param.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "" }
        let lower = raw.lowercased()
        if lower.hasPrefix("weixin://") || lower.hasPrefix("wxp://")
            || lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return raw
        }
        let fields = payFields(raw)
        guard !fields.isEmpty else { return "" }
        let mweb = firstValue(fields, ["mweb_url", "mwebUrl", "mweburl"])
        if isHTTPString(mweb) { return mweb }
        let h5 = firstValue(fields, ["h5_url", "h5Url", "payUrl", "pay_url", "url", "link"])
        if isHTTPString(h5) { return h5 }
        let codeURL = firstValue(fields, ["code_url", "codeUrl", "codeurl", "qr_code", "qrCode"])
        if !codeURL.isEmpty { return codeURL }
        if let generated = wechatSchemes(fields).first { return generated.absoluteString }
        if raw.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://.*", options: .regularExpression) != nil {
            return raw
        }
        return ""
    }

    private static func isHTTPString(_ value: String) -> Bool {
        guard let url = URL(string: value) else { return false }
        return isHTTPURL(url)
    }

    static func handoff(param: String, payType: Int) -> PayHandoff {
        var result = PayHandoff()
        let raw = param.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            result.note = "服务端没有返回支付串"
            return result
        }

        // 纯 scheme / HTTP 支付串要先按原样处理，不能被 `k=v` 字段解析拆成伪字段。
        let rawLower = raw.lowercased()
        if rawLower.hasPrefix("weixin://") || rawLower.hasPrefix("wxp://")
            || rawLower.hasPrefix("alipays://") {
            if let url = URL(string: raw) {
                result.schemes = [url]
                result.qr = raw
            }
            return result
        }
        if let url = URL(string: raw), isHTTPURL(url) {
            result.web = url
            if payType == payTypeWeChat || payType == payTypeWeChatLegacy || payType == payTypeAlipay {
                result.qr = raw
            }
            return result
        }

        let fields = payFields(raw)
        if !fields.isEmpty {
            let mweb = firstValue(fields, ["mweb_url", "mwebUrl", "mweburl"])
            let h5 = firstValue(fields, ["h5_url", "h5Url", "payUrl", "pay_url", "url", "link"])
            let codeURL = firstValue(fields, ["code_url", "codeUrl", "codeurl", "qr_code", "qrCode"])
            let ticket = firstValue(fields, ["ticket", "businessTicket"])

            if !codeURL.isEmpty { result.qr = codeURL }
            if !mweb.isEmpty, let url = URL(string: mweb), isHTTPURL(url) {
                result.web = url
            } else if !h5.isEmpty, let url = URL(string: h5), isHTTPURL(url) {
                result.web = url
            }

            if payType == payTypeWeChat || payType == payTypeWeChatLegacy {
                let appIdRepaired = needsWechatAppIdRepair(fields)
                let wap = wechatSchemes(fields)
                if !wap.isEmpty {
                    result.schemes = wap
                    result.isWechatAppParam = true
                    result.note = appIdRepaired
                        ? "检测到支付串未带微信 AppID，已用胖乖小程序 AppID \(wechatMiniAppId) 生成微信支付链接。若微信仍提示验签失败，请换余额 / 支付宝，或用另一台手机扫码。"
                        : "已生成微信支付链接（weixin://wap/pay）；若微信仍提示验签失败，请换余额 / 支付宝，或用另一台手机扫码。"
                }
                if looksLikeWeChatAppParam(fields) { result.isWechatAppParam = true }
                if !ticket.isEmpty,
                   let url = URL(string: "weixin://dl/business/?t=" + ticket),
                   isWeChatScheme(url.absoluteString),
                   !result.schemes.contains(url) {
                    result.schemes.append(url)
                }
                let codeLower = codeURL.lowercased()
                if (codeLower.hasPrefix("weixin://") || codeLower.hasPrefix("wxp://")),
                   let url = URL(string: codeURL), isWeChatScheme(codeURL),
                   !result.schemes.contains(url) {
                    result.schemes.insert(url, at: 0)
                }
                if result.web != nil {
                    result.note = "已拿到微信 H5 支付链接，支付面板会先尝试可用的微信 App/兼容链接，再打开 H5；也可以点「生成微信支付链接」复制备用链接。"
                } else if result.isWechatAppParam && result.schemes.isEmpty {
                    result.note = result.qr == nil
                        ? "服务端返回的是微信 App/JSAPI 支付参数。若这不是完整的 App 支付参数，无法直接拉起；请改用支付宝或余额。"
                        : "服务端返回的是微信 App/JSAPI 支付参数。若这不是完整的 App 支付参数，请用另一台手机扫描二维码，或改用支付宝/余额。"
                }
            }

            // 支付宝 orderString 可能是 k=v&... 形态；上面的字段解析会把它当字段表，
            // 但真正拉起仍需包进官方 alipays:// 入口（与胖乖 Android 兼容实现一致）。
            if result.qr == nil && result.web == nil && result.schemes.isEmpty
                && (payType == payTypeAlipay || payType == 15)
                && !raw.hasPrefix("{") && !raw.hasPrefix("[") {
                let encoded = SecureDigest.formEncode(raw)
                if let url = URL(string: "alipays://platformapi/startapp?appId=20000125&orderSuffix=" + encoded) {
                    result.schemes = [url]
                    result.qr = url.absoluteString
                }
            }

            if result.qr == nil && result.web == nil && result.schemes.isEmpty {
                let lower = raw.lowercased()
                if let url = URL(string: raw),
                   (lower.hasPrefix("weixin://") || lower.hasPrefix("wxp://")
                    || lower.hasPrefix("alipays://")) {
                    result.schemes = [url]
                }
            }
            // App/JSAPI parameters need a native WeChat SDK PayReq; they are not
            // a malformed payment string. Keep the SDK guidance instead of
            // overwriting it with the generic "no jump information" message.
            if !result.isWechatAppParam
                && result.qr == nil && result.web == nil && result.schemes.isEmpty {
                result.note = "支付串里没有可用的跳转信息"
            }
            return result
        }

        if raw.hasPrefix("weixin://") || raw.hasPrefix("wxp://") {
            if let url = URL(string: raw), isWeChatScheme(raw) {
                result.schemes = [url]
                result.qr = raw
            }
            return result
        }
        if let url = URL(string: raw), isHTTPURL(url) {
            result.web = url
            if payType == payTypeWeChat || payType == payTypeWeChatLegacy || payType == payTypeAlipay {
                result.qr = raw
            }
            return result
        }
        if raw.hasPrefix("{") || raw.hasPrefix("[") {
            result.note = "支付串格式无法识别"
            return result
        }

        switch payType {
        case payTypeAlipay, 15:
            let encoded = SecureDigest.formEncode(raw)
            if let url = URL(string: "alipays://platformapi/startapp?appId=20000125&orderSuffix=" + encoded) {
                result.schemes = [url]
                result.qr = url.absoluteString
            }
        case payTypeWeChat, payTypeWeChatLegacy:
            result.qr = raw
            result.note = "微信返回的是原始串，先用微信「扫一扫」扫下面的二维码"
        default:
            result.qr = raw
        }
        return result
    }

    static func jsonObject(_ raw: String) -> [String: Any]? {
        guard raw.hasPrefix("{"), let data = raw.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// 充值走官方 H5。真正的充值页是 `buyGold`（通用小票充值，只需 shopId），
    /// `user/recharge/operatorInfo` 只是「运营商信息」展示页，会显示「暂无运营商信息」。
    static let h5Base = "https://h5.qiekj.com/"

    /// 充值页（通用小票）：`buyGold?shopId=..&token=..`
    static func rechargeURL(token: String, shopId: String) -> URL? {
        guard !token.isEmpty, !shopId.isEmpty else { return nil }
        var components = URLComponents(string: h5Base + "buyGold")
        components?.queryItems = [
            URLQueryItem(name: "shopId", value: shopId),
            URLQueryItem(name: "token", value: token)
        ]
        return components?.url
    }

    /// 官方「我的钱包」页：`pages/wallet/myWallet/myWallet?token=..`
    static func walletURL(token: String) -> URL? {
        guard !token.isEmpty else { return nil }
        var components = URLComponents(string: h5Base + "pages/wallet/myWallet/myWallet")
        components?.queryItems = [URLQueryItem(name: "token", value: token)]
        return components?.url
    }

    /// 余额明细页：`pages/wallet/balanceDetail/balanceDetail?token=..`
    static func balanceDetailURL(token: String) -> URL? {
        guard !token.isEmpty else { return nil }
        var components = URLComponents(string: h5Base + "pages/wallet/balanceDetail/balanceDetail")
        components?.queryItems = [URLQueryItem(name: "token", value: token)]
        return components?.url
    }

    static func userAgent() -> String {
        let system = UIDevice.current.systemVersion
        return "QEUser/\(appVersion) (\(pkg); build:\(versionCode); iOS \(system); "
            + "userChannel:\(channel); version:\(appVersion))"
    }

    static func timestamp() -> String {
        String(Int(Date().timeIntervalSince1970 * 1000))
    }

    static func requestSign(path: String, token: String, timestamp: String) -> String {
        let raw = "appSecret=" + appSecret
            + "&channel=" + channel
            + "&timestamp=" + timestamp
            + "&token=" + token
            + "&version=" + appVersion
            + "&" + path
        return SecureDigest.sha256Hex(raw)
    }

    /// 官方二维码长这样：
    /// `https://h5.qiekj.com/skip?Company=qiekj&CommunicateType=1&Ver=4&NQT=c13d3b8d-…`
    /// 官方 H5（`pages_skip` chunk）就是把这个 URL 的 query 原样作为 `/goods/scan/v2` 的表单字段，
    /// 所以这里也按同样方式拆：保留 NQT / Company / CommunicateType / Ver / keepUsing，其余忽略。
    static func scanFields(from raw: String) -> [(String, String)] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed: Set<String> = ["NQT", "COMPANY", "COMMUNICATETYPE", "VER", "KEEPUSING"]
        var result: [(String, String)] = []
        var seen = Set<String>()

        if let url = URL(string: text),
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems {
            for item in items {
                let key = item.name
                let upper = key.uppercased()
                guard allowed.contains(upper), !seen.contains(upper) else { continue }
                guard let value = item.value, !value.isEmpty else { continue }
                seen.insert(upper)
                result.append((key, value))
            }
        }

        if result.isEmpty {
            // 手输的裸机器码、或 `NQT=xxx&…` 这类非 URL 串
            let separators = CharacterSet(charactersIn: "&?; ")
            for pair in text.components(separatedBy: separators) {
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if parts.count == 2 {
                    let upper = parts[0].uppercased()
                    guard allowed.contains(upper), !seen.contains(upper) else { continue }
                    seen.insert(upper)
                    result.append((String(parts[0]), String(parts[1])))
                }
            }
        }

        if !seen.contains("NQT"), !text.isEmpty, !text.lowercased().hasPrefix("http") {
            // 没有任何已知键：整串当机器码（手输 NQT）
            return [("NQT", text)]
        }
        return result
    }

    /// 从二维码/粘贴内容里取机器码本身，仅用于界面展示与日志。
    static func machineCode(from raw: String) -> String {
        let fields = scanFields(from: raw)
        for field in fields where field.0.uppercased() == "NQT" {
            return field.1
        }
        return fields.first?.1 ?? ""
    }
}

/// 统一响应包装。code == 0 为成功；2 / 401 表示未登录。
struct PGResponse {
    var httpStatus: Int = 0
    var body: String = ""
    var json: [String: Any] = [:]
    var transportError: String = ""
    /// 请求由 Task 取消产生，不是网络或服务端错误。
    var wasCancelled: Bool = false

    var failed: Bool { !transportError.isEmpty || wasCancelled }

    var code: Int {
        if let n = json["code"] as? NSNumber { return n.intValue }
        if let s = json["code"] as? String, let v = Int(s) { return v }
        if wasCancelled { return -999 }
        return failed ? -1 : -999
    }

    var message: String {
        if wasCancelled { return "请求已取消" }
        if failed { return transportError }
        if let m = json["msg"] as? String, !m.isEmpty { return m }
        return body.isEmpty ? "服务端没有返回内容" : String(body.prefix(200))
    }

    var dataObject: [String: Any]? { json["data"] as? [String: Any] }

    var dataArray: [[String: Any]]? { json["data"] as? [[String: Any]] }

    /// 服务端文案有几处会误导人，这里翻译成能照做的说法。
    /// 最典型：/goods/scan/v2 在 token 为空时回 `版本过低，请升级APP后再使用`，
    /// 实际与版本无关（换任何版本号都一样，带上任意非空 token 就恢复正常）。
    var friendlyMessage: String {
        let text = message
        if code == -1 && (text.contains("版本过低") || text.contains("升级")) {
            return "登录状态缺失，请先登录手机号账号再扫码"
        }
        if text.contains("设备未绑定") {
            return "这台机器没有在平台上绑定商家，暂时不能用（故障码 4000）"
        }
        return text
    }

    var ok: Bool { code == 0 }

    var isUnauthorized: Bool {
        if code == 2 || code == 401 { return true }
        let m = message
        return m.contains("未登录") || m.contains("登录已过期") || m.contains("登录过期")
            || m.contains("请重新登录") || m.contains("token失效") || m.contains("授权失效")
    }

    /// code 2128：上一笔没付款，把新订单挡住了，data 里带订单号。
    var unpaidBlockOrderId: String? {
        guard code == 2128 else { return nil }
        guard let obj = dataObject else { return nil }
        if let id = obj["incompleteOrderId"] as? String, !id.isEmpty { return id }
        if let no = obj["incompleteOrderNo"] as? String, !no.isEmpty { return no }
        return nil
    }

    /// `/pay/ticket/getAvailablePayTypeList` 的 `data` 数组。
    var payOptions: [WashingPayOption] {
        guard let array = dataArray else { return [] }
        return array.compactMap { row -> WashingPayOption? in
            let type = row.intValue("payType", -1)
            guard type > 0 else { return nil }
            return WashingPayOption(type: type,
                             name: row.text("payTypeName"),
                             isDefault: row.intValue("defaultFlag", 0) == 1)
        }
    }

    /// prePay 的 `data.payTypeList`（渠道没开通时服务端会在这里回可用的数字数组）。
    var payTypeList: [Int] {
        guard let obj = dataObject, let list = obj["payTypeList"] as? [Any] else { return [] }
        return list.compactMap { item in
            if let n = item as? NSNumber { return n.intValue }
            if let s = item as? String { return Int(s) }
            return nil
        }
    }
}

extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String {
        if let v = self[key] as? String { return v }
        if let v = self[key] as? NSNumber { return v.stringValue }
        return ""
    }

    func intValue(_ key: String, _ fallback: Int = 0) -> Int {
        if let n = self[key] as? NSNumber { return n.intValue }
        if let s = self[key] as? String, let v = Int(s) { return v }
        return fallback
    }

    func boolValue(_ key: String) -> Bool {
        if let b = self[key] as? Bool { return b }
        if let n = self[key] as? NSNumber { return n.boolValue }
        return false
    }
}
