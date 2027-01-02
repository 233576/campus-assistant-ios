import XCTest
@testable import CampusAssistant

final class AppSessionTests: XCTestCase {
    @MainActor
    private func attach(_ session: AppSession, _ mock: MockCourseService, username: String = "20240001") {
        session.attachClient(username: username, client: mock)
    }

    @MainActor
    func testConcurrentCallersShareSingleSuccessfulInitialization() async throws {
        let mock = MockCourseService(initializeDelayMilliseconds: 80)
        let session = AppSession()
        attach(session, mock)

        let allFetched = await withTaskGroup(of: Bool.self, returning: Bool.self) { group in
            for index in 0..<8 {
                group.addTask { @MainActor in
                    do {
                        _ = try await session.fetchCourses("课程\(index)")
                        return true
                    } catch {
                        return false
                    }
                }
            }
            var result = true
            for await ok in group {
                result = result && ok
            }
            return result
        }

        XCTAssertTrue(allFetched)
        XCTAssertTrue(session.inited)
        XCTAssertTrue(session.isLoggedIn)
        XCTAssertEqual(session.username, "20240001")
        let initializeCount = await mock.initializeCount
        let queries = await mock.fetchQueries
        XCTAssertEqual(initializeCount, 1)
        XCTAssertEqual(queries.count, 8)
        XCTAssertEqual(Set(queries).count, 8)
    }

    @MainActor
    func testFailedInitializationIsClearedAndRetriedByNextCall() async throws {
        let mock = MockCourseService()
        await mock.setInitializeError(ElytraError(.network, "temporary init failure"))
        let session = AppSession()
        attach(session, mock)

        do {
            _ = try await session.fetchCourses("高等数学")
            XCTFail("First call should surface the initialization failure")
        } catch let error as ElytraError {
            XCTAssertEqual(error.kind, .network)
            XCTAssertEqual(error.message, "temporary init failure")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }

        let firstCount = await mock.initializeCount
        XCTAssertEqual(firstCount, 1)
        XCTAssertFalse(session.inited)
        let fetchesAfterFailure = await mock.fetchQueries
        XCTAssertTrue(fetchesAfterFailure.isEmpty)

        await mock.setInitializeError(nil)
        let course = try await session.fetchCourses("高等数学")
        XCTAssertEqual(course.kchId, "kc-default")
        let secondCount = await mock.initializeCount
        XCTAssertEqual(secondCount, 2)
        XCTAssertTrue(session.inited)
        let queries = await mock.fetchQueries
        XCTAssertEqual(queries, ["高等数学"])
    }

    @MainActor
    func testLogoutDuringInitializationInvalidatesStaleCompletion() async throws {
        let mock = MockCourseService(initializeDelayMilliseconds: 140)
        let session = AppSession()
        attach(session, mock)

        let stale = Task { @MainActor in
            try await session.fetchCourses("高等数学")
        }
        try await Task.sleep(nanoseconds: 30_000_000)
        session.logout()

        XCTAssertNil(session.username)
        XCTAssertFalse(session.isLoggedIn)
        XCTAssertFalse(session.inited)
        XCTAssertNil(session.client)

        do {
            _ = try await stale.value
            XCTFail("A completion from the logged-out generation must not be returned")
        } catch let error as SessionError {
            XCTAssertEqual(error, .sessionChanged)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }

        // The stale call must never have reached fetchCourses after logout.
        let queries = await mock.fetchQueries
        XCTAssertTrue(queries.isEmpty)
        let initializeCount = await mock.initializeCount
        XCTAssertEqual(initializeCount, 1)
        XCTAssertFalse(session.inited)
    }

    @MainActor
    func testWaitForIdleDrainsOldClientBeforeAttachingNewAccount() async throws {
        let oldMock = MockCourseService(initializeDelayMilliseconds: 320)
        let newMock = MockCourseService(checkAccount: "20240002")
        let session = AppSession()
        attach(session, oldMock, username: "20240001")

        let stale = Task { @MainActor in
            do {
                _ = try await session.fetchCourses("高数")
                return false
            } catch is SessionError {
                return true
            } catch {
                return false
            }
        }
        try await Task.sleep(nanoseconds: 70_000_000)
        session.logout()

        let switchTask = Task { @MainActor in
            await session.waitForIdle()
            session.attachClient(username: "20240002", client: newMock)
        }
        try await Task.sleep(nanoseconds: 60_000_000)
        // The old in-flight initialization is still draining, so no new account
        // may be bound yet.
        XCTAssertNil(session.username)
        XCTAssertFalse(session.isLoggedIn)

        await switchTask.value
        XCTAssertEqual(session.username, "20240002")
        XCTAssertTrue(session.isLoggedIn)
        let staleWasInvalidated = await stale.value
        XCTAssertTrue(staleWasInvalidated)

        let course = try await session.fetchCourses("线性代数")
        XCTAssertEqual(course.kchId, "kc-default")
        let oldQueries = await oldMock.fetchQueries
        let newQueries = await newMock.fetchQueries
        XCTAssertTrue(oldQueries.isEmpty)
        XCTAssertEqual(newQueries, ["线性代数"])
        let oldInitCount = await oldMock.initializeCount
        let newInitCount = await newMock.initializeCount
        XCTAssertEqual(oldInitCount, 1)
        XCTAssertEqual(newInitCount, 1)
    }

    @MainActor
    func testReinitInvalidatesContextAndInitializesAgain() async throws {
        let mock = MockCourseService()
        let session = AppSession()
        attach(session, mock)

        try await session.ensureInit()
        XCTAssertTrue(session.inited)
        var count = await mock.initializeCount
        XCTAssertEqual(count, 1)

        try await session.reinit()
        XCTAssertTrue(session.inited)
        count = await mock.initializeCount
        XCTAssertEqual(count, 2)

        _ = try await session.fetchCourses("数据库")
        count = await mock.initializeCount
        XCTAssertEqual(count, 2)
        let queries = await mock.fetchQueries
        XCTAssertEqual(queries, ["数据库"])
    }

    @MainActor
    func testVerifyLoginAndSelectUseCurrentSession() async throws {
        let mock = MockCourseService(checkAccount: "20240009")
        let session = AppSession()
        attach(session, mock)

        let account = try await session.verifyLogin()
        XCTAssertEqual(account, "20240009")
        let detail = try await session.selectCourse(courseId: "kc-1", courseDoId: "do-1")
        XCTAssertTrue(detail.isSuccess)
        let checkCount = await mock.checkLoginCount
        let calls = await mock.selectCallKeys
        XCTAssertEqual(checkCount, 1)
        XCTAssertEqual(calls, ["kc-1:do-1"])
        let initCount = await mock.initializeCount
        XCTAssertEqual(initCount, 1)
    }

    @MainActor
    func testLoggedOutSessionRejectsAllOperations() async {
        let session = AppSession()
        XCTAssertFalse(session.isLoggedIn)
        XCTAssertNil(session.client)
        XCTAssertFalse(session.inited)

        do {
            _ = try await session.verifyLogin()
            XCTFail("verifyLogin should require a client")
        } catch let error as SessionError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await session.fetchCourses("高数")
            XCTFail("fetchCourses should require a client")
        } catch let error as SessionError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await session.selectCourse(courseId: "kc", courseDoId: "do")
            XCTFail("selectCourse should require a client")
        } catch let error as SessionError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            try await session.ensureInit()
            XCTFail("ensureInit should require a client")
        } catch let error as SessionError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            try await session.reinit()
            XCTFail("reinit should require a client")
        } catch let error as SessionError {
            XCTAssertEqual(error, .notLoggedIn)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // No client is attached, so waiting for idle must return immediately.
        await session.waitForIdle()
    }
}
