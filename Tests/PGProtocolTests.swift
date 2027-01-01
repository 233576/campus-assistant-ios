import Foundation
import XCTest
@testable import CampusAssistant

final class PGProtocolTests: XCTestCase {
    private let weChatAppJSON = """
    {"appid":"wxtest","partnerid":"1900000109","prepayid":"wx201410272009395522657a690389285100","package":"Sign=WXPay","noncestr":"5K8264ILTKCH16CQ2502SI8ZNMTM67VS","timestamp":"1414561699","sign":"TEST_SIGN"}
    """

    func testWeChatAppJSONWithoutCodeURLKeepsSDKGuidance() {
        let result = PGProtocol.handoff(param: weChatAppJSON, payType: PGProtocol.payTypeWeChat)
        XCTAssertTrue(result.isWechatAppParam)
        XCTAssertFalse(result.canOpen)
        XCTAssertNil(result.qr)
        XCTAssertTrue(result.note.contains("OpenSDK"), "got note: \(result.note)")
        XCTAssertFalse(result.note.contains("没有可用的跳转信息"))
    }

    func testWeChatAppJSONWithCodeURLStillOffersQRCode() {
        let base = weChatAppJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = String(base.dropLast()) + ",\"code_url\":\"weixin://wxpay/bizpayurl?pr=test123\"}"
        let result = PGProtocol.handoff(param: combined, payType: PGProtocol.payTypeWeChat)
        XCTAssertTrue(result.isWechatAppParam)
        XCTAssertEqual(result.qr, "weixin://wxpay/bizpayurl?pr=test123")
        XCTAssertTrue(result.canOpen)
    }

    func testRawWeChatCodeURLIsStillAnOriginalScheme() {
        let raw = "weixin://wxpay/bizpayurl?pr=test123"
        let result = PGProtocol.handoff(param: raw, payType: PGProtocol.payTypeWeChat)
        XCTAssertEqual(result.qr, raw)
        XCTAssertEqual(result.schemes.map(\.absoluteString), [raw])
        XCTAssertTrue(result.canOpen)
    }
}
