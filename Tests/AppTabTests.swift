import XCTest
@testable import CampusAssistant

final class AppTabTests: XCTestCase {
    func testRootTabsMatchApprovedArchitecture() {
        XCTAssertEqual(AppTab.allCases, [.washingMachine, .giWiFi, .courseGrab, .account])
        XCTAssertEqual(AppTab.allCases.map(\.title), ["洗衣机", "校园网", "抢课", "我的"])
        XCTAssertEqual(AppTab.courseGrab.systemImage, "graduationcap.fill")
    }
}
