import XCTest
@testable import CampusAssistant

final class AppTabTests: XCTestCase {
    func testRootTabsMatchApprovedArchitecture() {
        XCTAssertEqual(AppTab.allCases, [.washingMachine, .giWiFi, .account])
        XCTAssertEqual(AppTab.allCases.map(\.title), ["洗衣机", "校园网", "我的"])
    }
}

