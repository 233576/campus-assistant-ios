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

        guard !partnerId.isEmpty,
              !prepayId.isEmpty,
              !nonceStr.isEmpty,
              !sign.isEmpty,
              let seconds = UInt32(stamp) else {
            return nil
        }

        self.serverAppId = WeChatConfiguration.isValidAppId(appId) ? appId : nil
        self.partnerId = partnerId
        self.prepayId = prepayId
        self.nonceStr = nonceStr
        self.timeStamp = seconds
        self.package = package.isEmpty ? "Sign=WXPay" : package
        self.sign = sign
    }
}
