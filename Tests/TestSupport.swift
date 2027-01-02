import Foundation
import XCTest
@testable import CampusAssistant

/// Scriptable in-memory CourseService used by session and auto-grab tests.
/// All mutable state is actor-isolated, so it is safe to share with child tasks.
actor MockCourseService: CourseService {
    var checkAccount: String
    var loginResult: String
    var initializeError: ElytraError?
    var initializeDelayMilliseconds: Int
    var fetchHandler: (@Sendable (String) async throws -> Course)?
    var selectHandler: (@Sendable (String, String) async throws -> SelectCourseResponse)?
    var cookiesToInsert: String?

    private(set) var loginCallCount = 0
    private(set) var clearSessionCount = 0
    private(set) var checkLoginCount = 0
    private(set) var initializeCount = 0
    private(set) var fetchQueries: [String] = []
    private(set) var selectCallCount = 0
    private(set) var selectCallKeys: [String] = []

    init(
        checkAccount: String = "20240001",
        loginResult: String? = nil,
        initializeDelayMilliseconds: Int = 0
    ) {
        self.checkAccount = checkAccount
        self.loginResult = loginResult ?? checkAccount
        self.initializeDelayMilliseconds = initializeDelayMilliseconds
    }

    func setInitializeError(_ error: ElytraError?) {
        initializeError = error
    }

    func setInitializeDelay(milliseconds: Int) {
        initializeDelayMilliseconds = milliseconds
    }

    func setFetchHandler(_ handler: (@Sendable (String) async throws -> Course)?) {
        fetchHandler = handler
    }

    func setSelectHandler(_ handler: (@Sendable (String, String) async throws -> SelectCourseResponse)?) {
        selectHandler = handler
    }

    // MARK: CourseService

    func login(username: String, password: String) async throws -> String {
        loginCallCount += 1
        return loginResult
    }

    func insertCookies(_ raw: String) async throws {
        cookiesToInsert = raw
    }

    func clearSession() async {
        clearSessionCount += 1
    }

    func checkLogin() async throws -> String {
        checkLoginCount += 1
        return checkAccount
    }

    func initialize() async throws {
        initializeCount += 1
        if initializeDelayMilliseconds > 0 {
            try await Task.sleep(nanoseconds: UInt64(initializeDelayMilliseconds) * 1_000_000)
        }
        if let initializeError {
            throw initializeError
        }
    }

    func fetchCourses(query: String) async throws -> Course {
        fetchQueries.append(query)
        if let fetchHandler {
            return try await fetchHandler(query)
        }
        return TestFixtures.course(
            kchId: "kc-default",
            sections: [
                Jxb(jxbId: "jxb-default", doId: "do-default", jsxx: "张三", sksj: "周一 1-2节")
            ]
        )
    }

    func selectCourse(courseId: String, courseDoId: String) async throws -> SelectCourseResponse {
        selectCallCount += 1
        selectCallKeys.append("\(courseId):\(courseDoId)")
        if let selectHandler {
            return try await selectHandler(courseId, courseDoId)
        }
        return SelectCourseResponse(flag: "1", msg: nil)
    }
}

enum TestFixtures {
    static func section(
        doId: String,
        jxbId: String? = nil,
        teacher: String = "张三",
        time: String = "周一 1-2节"
    ) -> Jxb {
        Jxb(jxbId: jxbId ?? "jxb-\(doId)", doId: doId, jsxx: teacher, sksj: time)
    }

    static func course(kchId: String, sections: [Jxb]) -> Course {
        Course(xkkzId: "xkkz-test", kchId: kchId, jxb: sections)
    }
}

func makeTestCookieError(
    _ operation: () throws -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    do {
        try operation()
        XCTFail("Expected ElytraError.cookieError", file: file, line: line)
    } catch let error as ElytraError {
        XCTAssertEqual(error.kind, .cookieError, file: file, line: line)
    } catch {
        XCTFail("Unexpected error: \(error)", file: file, line: line)
    }
}
