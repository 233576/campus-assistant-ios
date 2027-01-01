import Foundation
import XCTest
@testable import CampusAssistant

final class PGProtocolTests: XCTestCase {
    private let officialAppId = "wxfe32bf17aed1de7a"
    private let legacyMiniAppId = "wxd1eab8ed00ec3c5b"
    private let weChatAppJSON = """
    {"appid":"wxtest","partnerid":"1900000109","prepayid":"wx201410272009395522657a690389285100","package":"Sign=WXPay","noncestr":"5K8264ILTKCH16CQ2502SI8ZNMTM67VS","timestamp":"1414561699","sign":"TEST_SIGN"}
    """
    private let weChatJSAPIJSON = """
    {"nonceStr":"n","package":"prepay_id=wx123","paySign":"TEST_SIGN","signType":"HMAC-SHA256","timeStamp":"1700000000"}
    """

    func testWeChatAppJSONKeepsSDKFieldsAndOffersGeneratedBackupLink() {
        let result = PGProtocol.handoff(param: weChatAppJSON, payType: PGProtocol.payTypeWeChat)
        XCTAssertTrue(result.isWechatAppParam)
        XCTAssertTrue(result.canOpen)
        XCTAssertNil(result.qr)
        XCTAssertFalse(result.note.isEmpty)
        XCTAssertFalse(result.note.contains("没有可用的跳转信息"))

        let first = result.schemes.first?.absoluteString ?? ""
        XCTAssertTrue(first.hasPrefix("weixin://wap/pay?"))
        XCTAssertTrue(first.contains("appid=wxtest"))
        XCTAssertTrue(first.contains("prepayid=wx201410272009395522657a690389285100"))
        XCTAssertFalse(first.contains("partnerid="), "标准候选不带 partnerid；备用候选才带")
    }

    func testWeChatAppJSONWithCodeURLKeepsOriginalCodeURLForQR() {
        let base = weChatAppJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = String(base.dropLast()) + ",\"code_url\":\"weixin://wxpay/bizpayurl?pr=test123\"}"
        let result = PGProtocol.handoff(param: combined, payType: PGProtocol.payTypeWeChat)
        XCTAssertTrue(result.isWechatAppParam)
        XCTAssertEqual(result.qr, "weixin://wxpay/bizpayurl?pr=test123")
        XCTAssertTrue(result.canOpen)
        XCTAssertEqual(result.schemes.first?.absoluteString, "weixin://wxpay/bizpayurl?pr=test123")
    }

    func testRawWeChatCodeURLIsStillAnOriginalScheme() {
        let raw = "weixin://wxpay/bizpayurl?pr=test123"
        let result = PGProtocol.handoff(param: raw, payType: PGProtocol.payTypeWeChat)
        XCTAssertEqual(result.qr, raw)
        XCTAssertEqual(result.schemes.map(\.absoluteString), [raw])
        XCTAssertTrue(result.canOpen)
    }

    func testJSAPIWithoutAppIdOrPartnerIdCanGenerateOfficialAppIdCompatibilityLink() {
        let result = PGProtocol.handoff(param: weChatJSAPIJSON, payType: PGProtocol.payTypeWeChat)
        XCTAssertTrue(result.isWechatAppParam)
        XCTAssertTrue(result.canOpen)
        XCTAssertNil(result.qr)

        let link = result.schemes.first?.absoluteString ?? ""
        XCTAssertTrue(link.hasPrefix("weixin://wap/pay?"))
        XCTAssertTrue(link.contains("appid=\(officialAppId)"))
        XCTAssertTrue(link.contains("prepayid=wx123"))
        XCTAssertTrue(link.contains("package=prepay_id%3Dwx123"))
        XCTAssertTrue(link.contains("sign=TEST_SIGN"))
        XCTAssertFalse(link.contains("partnerid="))

        XCTAssertEqual(PGProtocol.wechatPaymentLink(param: weChatJSAPIJSON), link)
        XCTAssertTrue(result.note.contains("AppID"))
        XCTAssertNil(
            WeChatPayRequest(fields: PGProtocol.payFields(weChatJSAPIJSON)),
            "缺 partnerId 的 JSAPI 参数不能直接当 App PayReq"
        )
    }

    func testLegacyMiniProgramAppIdIsRepairedOnlyInCompatibilityLink() {
        let json = """
        {"appid":"\(legacyMiniAppId)","nonceStr":"n","package":"prepay_id=wx123","paySign":"TEST_SIGN","signType":"HMAC-SHA256","timeStamp":"1700000000"}
        """
        let result = PGProtocol.handoff(param: json, payType: PGProtocol.payTypeWeChat)
        let link = result.schemes.first?.absoluteString ?? ""
        XCTAssertTrue(link.contains("appid=\(officialAppId)"))
        XCTAssertFalse(link.contains(legacyMiniAppId))
        XCTAssertTrue(result.note.contains("AppID"))
    }

    func testServerH5LinkIsPreferredByGeneratedLinkHelper() {
        let json = """
        {"mweb_url":"https://pay.example.test/h5?order=1","appid":"wxtest","nonceStr":"n","package":"prepay_id=wx123","paySign":"TEST_SIGN","timeStamp":"1700000000"}
        """
        XCTAssertEqual(
            PGProtocol.wechatPaymentLink(param: json),
            "https://pay.example.test/h5?order=1"
        )
        let result = PGProtocol.handoff(param: json, payType: PGProtocol.payTypeWeChat)
        XCTAssertEqual(result.web?.absoluteString, "https://pay.example.test/h5?order=1")
        XCTAssertTrue(result.note.contains("H5"))
    }

    func testAlipayOrderStringIsWrappedInOfficialScheme() {
        let raw = "app_id=2021000000000000&biz_content=%7B%22out_trade_no%22%3A%22T1%22%7D&method=alipay.trade.app.pay&sign=TEST_SIGN&sign_type=RSA2"
        let result = PGProtocol.handoff(param: raw, payType: PGProtocol.payTypeAlipay)
        let scheme = result.schemes.first?.absoluteString ?? ""
        XCTAssertTrue(scheme.hasPrefix("alipays://platformapi/startapp?appId=20000125&orderSuffix="))
        XCTAssertTrue(result.canOpen)
        XCTAssertEqual(result.qr, scheme)
    }
}
