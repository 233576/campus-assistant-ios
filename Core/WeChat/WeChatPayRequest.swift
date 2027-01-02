import Foundation

/// `PayReq` 所需的 App 支付参数。
///
/// 只解析微信 App 支付字段，不会把 JSAPI / 小程序支付参数拼成 App 支付请求。
struct WeChatPayRequest: Equatable {
    let serverAppId: String?
    let partnerId: String
    let prepayId: String
    let nonceStr: String
    let timeStamp: UInt32
    let package: String
    let sign: String

    init?(fields: [String: String]) {
        func pick(_ keys: [String]) -> String {
            for key in keys {
                if let value = fields[key], !value.isEmpty { return value }
            }
            let lowered = keys.map { $0.lowercased() }
            for (key, value) in fields where lowered.contains(key.lowercased()) {
                if !value.isEmpty { return value }
            }
            return ""
        }

        let appId = pick(["appid", "appId", "app_id"])
        let partnerId = pick(["partnerid", "partnerId", "partner_id", "mch_id", "mchId"])
        let prepayId = pick(["prepayid", "prepayId", "prepay_id"])
        let nonceStr = pick(["noncestr", "nonceStr", "nonce_str"])
        let stamp = pick(["timestamp", "timeStamp", "time_stamp"])
        let package = pick(["package", "packageValue"])
        let sign = pick(["sign", "paySign", "pay_sign"])

        // 与胖乖 1.0.21 的 WeChatPay.parse 对齐：是否进入 App PayReq 路径只看
        // partnerId / prepayId / sign；nonceStr 与 timestamp 缺失时由 SDK 调用方兜底。
        guard !partnerId.isEmpty,
              !prepayId.isEmpty,
              !sign.isEmpty else {
            return nil
        }
        let seconds = UInt32(stamp) ?? UInt32(Date().timeIntervalSince1970)

        self.serverAppId = WeChatConfiguration.isValidAppId(appId) ? appId : nil
        self.partnerId = partnerId
        self.prepayId = prepayId
        self.nonceStr = nonceStr
        self.timeStamp = seconds
        self.package = package.isEmpty ? "Sign=WXPay" : package
        self.sign = sign
    }
}
