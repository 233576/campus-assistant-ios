import XCTest
@testable import CampusAssistant

@MainActor
final class AutoGrabEngineTests: XCTestCase {
    private struct Harness {
        let mock: MockCourseService
        let session: AppSession
        let logs: LogStore
        let engine: AutoGrabEngine
    }

    private func makeHarness(mock: MockCourseService = MockCourseService()) -> Harness {
        let session = AppSession()
        session.attachClient(username: "20240001", client: mock)
        let logs = LogStore()
        let engine = AutoGrabEngine(session: session, logs: logs)
        return Harness(mock: mock, session: session, logs: logs, engine: engine)
    }

    @discardableResult
    private func waitUntil(
        timeout: TimeInterval = 4,
        _ condition: @MainActor () async -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if await condition() { return true }
            if Date() >= deadline { return false }
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
    }

    private func task(_ h: Harness, at index: Int = 0) throws -> KeywordTaskState {
        try XCTUnwrap(h.engine.tasks.indices.contains(index) ? h.engine.tasks[index] : nil)
    }

    // MARK: - Task list

    func testKeywordListNormalizesAndDeduplicates() {
        let h = makeHarness()
        XCTAssertFalse(h.engine.start())
        XCTAssertFalse(h.engine.addTask(keyword: "   "))
        XCTAssertTrue(h.engine.tasks.isEmpty)

        XCTAssertTrue(h.engine.addTask(keyword: "  高等数学  ", teacher: " 李四 ", time: "  "))
        XCTAssertEqual(h.engine.tasks.count, 1)
        XCTAssertEqual(h.engine.tasks[0].keyword, "高等数学")
        XCTAssertEqual(h.engine.tasks[0].teacher, "李四")
        XCTAssertNil(h.engine.tasks[0].time)
        XCTAssertEqual(h.engine.tasks[0].status, .pending)

        // Same keyword and filters (blank time equals nil) is a duplicate.
        XCTAssertFalse(h.engine.addTask(keyword: "高等数学", teacher: "李四", time: ""))
        XCTAssertFalse(h.engine.addTask(keyword: "高等数学", teacher: "李四"))
        // A different filter combination is a distinct task.
        XCTAssertTrue(h.engine.addTask(keyword: "高等数学", teacher: "王五"))
        XCTAssertTrue(h.engine.addTask(keyword: "高等数学"))
        XCTAssertTrue(h.engine.addTask(keyword: "大学英语", time: "周三"))
        XCTAssertEqual(h.engine.tasks.count, 4)

        let removed = h.engine.tasks[1].id
        h.engine.removeTask(id: removed)
        XCTAssertEqual(h.engine.tasks.count, 3)
        XCTAssertFalse(h.engine.tasks.contains { $0.id == removed })
        // Removing an unknown id is harmless.
        h.engine.removeTask(id: removed)
        XCTAssertEqual(h.engine.tasks.count, 3)
    }

    func testStartRequiresLoginAndCreatesEngineSession() async throws {
        let h = makeHarness()
        XCTAssertTrue(h.engine.addTask(keyword: "高等数学"))
        h.session.logout()
        XCTAssertFalse(h.engine.start())
        XCTAssertFalse(h.engine.running)

        h.session.attachClient(username: "20240001", client: h.mock)
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 10))
        XCTAssertTrue(h.engine.running)
        XCTAssertEqual(h.engine.strategy, .parallel)
        XCTAssertEqual(h.engine.retryBaseMilliseconds, 100)
        XCTAssertFalse(h.engine.addTask(keyword: "启动后不可添加"))
        XCTAssertFalse(h.engine.start())

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished)
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertEqual(state.attempts, 1)
        XCTAssertEqual(h.engine.tasks.count, 1)
    }

    // MARK: - Polling and strategy

    func testEmptyUnfilteredResultPollsThenSucceeds() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            let fetchNumber = await mock.fetchQueries.count
            if fetchNumber == 1 {
                return TestFixtures.course(kchId: "kc-empty", sections: [])
            }
            return TestFixtures.course(
                kchId: "kc-data",
                sections: [TestFixtures.section(doId: "do-data", teacher: "张三", time: "周一 1-2节")]
            )
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "高等数学"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertEqual(state.attempts, 2)
        XCTAssertTrue(state.note.contains("选课成功"), state.note)
        XCTAssertEqual(state.retryReason, .polling)
        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(selectKeys, ["kc-data:do-data"])
        let messages = h.logs.entries.map(\.message)
        XCTAssertEqual(messages.filter { $0.hasPrefix("Course fetched:") }.count, 2)
        XCTAssertEqual(messages.filter { $0.hasPrefix("SelectCourseResponse:") }.count, 1)
        XCTAssertTrue(messages.contains { $0.contains("jxb_count=0") })
        XCTAssertTrue(messages.contains { $0.contains("flag=1") })
    }

    func testSequentialRunsNonSettledTasksInListOrder() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { query in
            if query == "A-筛选失败" {
                return TestFixtures.course(
                    kchId: "kc-a",
                    sections: [TestFixtures.section(doId: "do-a", teacher: "张三", time: "周一")]
                )
            }
            return TestFixtures.course(
                kchId: "kc-b",
                sections: [TestFixtures.section(doId: "do-b", teacher: "李四", time: "周二")]
            )
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "A-筛选失败", teacher: "李四"))
        XCTAssertTrue(h.engine.addTask(keyword: "B-成功"))
        XCTAssertTrue(h.engine.start(strategy: .sequential, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        XCTAssertEqual(h.engine.strategy, .sequential)
        let fetchQueries = await mock.fetchQueries
        XCTAssertEqual(fetchQueries, ["A-筛选失败", "B-成功"])
        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(selectKeys, ["kc-b:do-b"])

        let first = try task(h, at: 0)
        let second = try task(h, at: 1)
        XCTAssertEqual(first.status, .giveUp)
        XCTAssertEqual(first.attempts, 1)
        XCTAssertTrue(first.note.contains("未找到符合筛选条件的教学班"), first.note)
        XCTAssertEqual(second.status, .success)
        XCTAssertEqual(second.attempts, 1)
        XCTAssertTrue(second.note.contains("李四 - 选课成功"), second.note)
    }

    func testParallelSettlesEachKeywordIndependentlyAndLogsOutcomes() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { query in
            if query == "高等数学" {
                return TestFixtures.course(
                    kchId: "kc-math",
                    sections: [TestFixtures.section(doId: "do-success", teacher: "张三")]
                )
            }
            return TestFixtures.course(
                kchId: "kc-english",
                sections: [TestFixtures.section(doId: "do-english", teacher: "王五")]
            )
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "高等数学"))
        XCTAssertTrue(h.engine.addTask(keyword: "大学英语"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let math = try task(h, at: 0)
        let english = try task(h, at: 1)
        XCTAssertEqual(math.status, .success)
        XCTAssertEqual(math.attempts, 1)
        XCTAssertEqual(math.note, "张三 - 选课成功")
        XCTAssertEqual(english.status, .success)
        XCTAssertEqual(english.attempts, 1)
        XCTAssertEqual(english.note, "王五 - 选课成功")

        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(Set(selectKeys), Set(["kc-math:do-success", "kc-english:do-english"]))
        let messages = h.logs.entries.map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("keyword=\"高等数学\"") && $0.contains("flag=1") })
        XCTAssertTrue(messages.contains { $0.contains("keyword=\"大学英语\"") && $0.contains("flag=1") })
        XCTAssertEqual(h.logs.entries.filter { $0.level == .error }.count, 0)
    }

    // MARK: - Response classification inside the loop

    func testGenericRetryMovesToNextCandidateInSameAttempt() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            TestFixtures.course(
                kchId: "kc-multi",
                sections: [
                    TestFixtures.section(doId: "do-first", teacher: "张三"),
                    TestFixtures.section(doId: "do-second", teacher: "李四")
                ]
            )
        }
        await mock.setSelectHandler { _, _ in
            let call = await mock.selectCallCount
            if call == 1 {
                return SelectCourseResponse(flag: "0", msg: "系统繁忙，请稍后再试")
            }
            return SelectCourseResponse(flag: "1", msg: nil)
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "多教学班"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertEqual(state.attempts, 1)
        XCTAssertEqual(state.note, "李四 - 选课成功")
        let fetchCount = await mock.fetchQueries.count
        XCTAssertEqual(fetchCount, 1)
        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(selectKeys, ["kc-multi:do-first", "kc-multi:do-second"])
    }

    func testLimitReachedResponseGivesUpTaskWithoutTryingLaterSections() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            TestFixtures.course(
                kchId: "kc-limit",
                sections: [
                    TestFixtures.section(doId: "do-limit", teacher: "李四"),
                    TestFixtures.section(doId: "do-later", teacher: "王五")
                ]
            )
        }
        await mock.setSelectHandler { _, _ in
            SelectCourseResponse(
                flag: "0",
                msg: "超过体育分项本学期本专业最高选课门次限制，不可选！"
            )
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "已达上限"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .giveUp)
        XCTAssertEqual(state.attempts, 1)
        XCTAssertEqual(state.note, "李四 - 无法选择（第 1 次）")
        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(selectKeys, ["kc-limit:do-limit"])
        let messages = h.logs.entries.map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("flag=0") && $0.contains("超过体育分项") })
        XCTAssertEqual(h.logs.entries.filter { $0.level == .error }.count, 0)
    }

    func testRateLimitBackoffThenSuccess() async throws {
        let mock = MockCourseService()
        await mock.setSelectHandler { _, _ in
            let call = await mock.selectCallCount
            if call == 1 {
                return SelectCourseResponse(flag: "0", msg: "选课频率过高，请稍后重试！")
            }
            return SelectCourseResponse(flag: "1", msg: nil)
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "限流课程"))
        let startedAt = Date()
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let elapsed = Date().timeIntervalSince(startedAt)
        XCTAssertGreaterThanOrEqual(elapsed, 0.42, "Rate-limit backoff starts at about 500 ms")
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertEqual(state.attempts, 2)
        XCTAssertEqual(state.retryReason, .rateLimited)
        XCTAssertEqual(state.backoffStreak, 1)
        let selectCount = await mock.selectCallCount
        XCTAssertEqual(selectCount, 2)
        let messages = h.logs.entries.map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("flag=0") && $0.contains("频率过高") })
        XCTAssertEqual(h.logs.entries.filter { $0.level == .error }.count, 0)
    }

    func testNetworkErrorBacksOffThenSuccess() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            let call = await mock.fetchQueries.count
            if call == 1 {
                throw ElytraError(.network, "offline test failure")
            }
            return TestFixtures.course(
                kchId: "kc-net",
                sections: [TestFixtures.section(doId: "do-net", teacher: "张三")]
            )
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "网络课程"))
        let startedAt = Date()
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let elapsed = Date().timeIntervalSince(startedAt)
        XCTAssertGreaterThanOrEqual(elapsed, 0.85, "Network backoff starts at about 1000 ms")
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertEqual(state.attempts, 2)
        XCTAssertEqual(state.retryReason, .network)
        XCTAssertEqual(state.backoffStreak, 1)
        let fetchCount = await mock.fetchQueries.count
        XCTAssertEqual(fetchCount, 2)
        let selectKeys = await mock.selectCallKeys
        XCTAssertEqual(selectKeys, ["kc-net:do-net"])
        let messages = h.logs.entries.map(\.message)
        XCTAssertTrue(messages.contains { $0.hasPrefix("Auto-grab error:") && $0.contains("offline test failure") })
        XCTAssertTrue(messages.contains { $0.hasPrefix("Course fetched:") && $0.contains("jxb_count=1") })
    }

    // MARK: - Cooperative cancellation

    func testCancelLetsInFlightSuccessSettleTask() async throws {
        let mock = MockCourseService()
        await mock.setSelectHandler { _, _ in
            try await Task.sleep(nanoseconds: 500_000_000)
            return SelectCourseResponse(flag: "1", msg: nil)
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "取消中的成功"))
        XCTAssertEqual(try task(h).status, .pending)
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let selectStarted = await waitUntil { (await mock.selectCallCount) >= 1 }
        XCTAssertTrue(selectStarted, "select request never started")
        XCTAssertEqual(try task(h).note, "查询中...")
        h.engine.cancel()
        XCTAssertTrue(h.engine.cancelling)
        XCTAssertTrue(h.engine.running, "The engine must wait for the in-flight request")
        XCTAssertEqual(try task(h).status, .running)

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .success)
        XCTAssertTrue(state.note.contains("选课成功"), state.note)
        XCTAssertEqual(state.attempts, 1)
        XCTAssertFalse(h.engine.running)
        XCTAssertFalse(h.engine.cancelling)
        let selectCount = await mock.selectCallCount
        XCTAssertEqual(selectCount, 1)
    }

    func testCancelDuringDelayedRetryOutcomeResetsTaskToPending() async throws {
        let mock = MockCourseService()
        await mock.setSelectHandler { _, _ in
            try await Task.sleep(nanoseconds: 500_000_000)
            return SelectCourseResponse(flag: "0", msg: "选课频率过高，请稍后重试！")
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "取消后不应继续重试"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let selectStarted = await waitUntil { (await mock.selectCallCount) >= 1 }
        XCTAssertTrue(selectStarted, "select request never started")
        h.engine.cancel()
        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .pending)
        XCTAssertEqual(state.note, "")
        XCTAssertEqual(state.attempts, 1)
        let selectCount = await mock.selectCallCount
        XCTAssertEqual(selectCount, 1, "Cancellation must suppress the retry outcome")
        XCTAssertFalse(h.engine.cancelling)
        XCTAssertEqual(h.logs.entries.filter { $0.level == .error }.count, 0)
    }

    // MARK: - Terminal errors and login expiry

    func testMissingCourseGivesUpAndStopsPolling() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            throw ElytraError(.jxbNotFound, "course not found in search results")
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "不存在的课程"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        let state = try task(h)
        XCTAssertEqual(state.status, .giveUp)
        XCTAssertEqual(state.attempts, 1)
        XCTAssertTrue(state.note.contains("未找到对应课程或教学班"), state.note)
        let fetchCount = await mock.fetchQueries.count
        let selectCount = await mock.selectCallCount
        XCTAssertEqual(fetchCount, 1)
        XCTAssertEqual(selectCount, 0)
        let messages = h.logs.entries.map(\.message)
        XCTAssertTrue(messages.contains { $0.hasPrefix("Auto-grab error:") && $0.contains("course not found") })
    }

    func testLoginExpiryResetsPendingTaskAndLogsOutAfterRun() async throws {
        let mock = MockCourseService()
        await mock.setFetchHandler { _ in
            throw ElytraError(.loginFailed, "not logged in")
        }
        let h = makeHarness(mock: mock)
        XCTAssertTrue(h.engine.addTask(keyword: "登录失效课程"))
        XCTAssertEqual(try task(h).status, .pending)
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        XCTAssertFalse(h.session.isLoggedIn)
        XCTAssertNil(h.session.client)
        XCTAssertNil(h.session.username)
        XCTAssertFalse(h.session.inited)
        let state = try task(h)
        XCTAssertEqual(state.status, .pending)
        XCTAssertEqual(state.note, "")
        XCTAssertEqual(state.attempts, 1)
        let errorMessages = h.logs.entries.filter { $0.level == .error }.map(\.message)
        XCTAssertTrue(errorMessages.contains { $0.contains("检测到登录失效") }, "\(errorMessages)")
        XCTAssertEqual(errorMessages.filter { $0.contains("检测到登录失效") }.count, 2)
        let fetchQueries = await mock.fetchQueries
        XCTAssertEqual(fetchQueries, ["登录失效课程"])
    }

    func testStaleLoginExpiryNeverLogsOutANewerSession() async throws {
        let oldMock = MockCourseService(checkAccount: "20240001")
        await oldMock.setFetchHandler { _ in
            try await Task.sleep(nanoseconds: 320_000_000)
            throw ElytraError(.loginFailed, "expired on the old account")
        }
        let h = makeHarness(mock: oldMock)
        h.session.attachClient(username: "20240001", client: oldMock)
        XCTAssertTrue(h.engine.addTask(keyword: "旧账号课程"))
        XCTAssertTrue(h.engine.start(strategy: .parallel, retryIntervalMs: 100))

        let fetchStarted = await waitUntil { (await oldMock.fetchQueries.count) >= 1 }
        XCTAssertTrue(fetchStarted, "old account fetch never started")
        // The user logs out manually while the request is still in flight, then
        // waits for it to drain and binds a different account.
        h.session.logout()
        let newMock = MockCourseService(checkAccount: "20240002")
        let switchTask = Task { @MainActor in
            await h.session.waitForIdle()
            h.session.attachClient(username: "20240002", client: newMock)
        }
        await switchTask.value
        XCTAssertEqual(h.session.username, "20240002")

        let finished = await waitUntil { !h.engine.running }
        XCTAssertTrue(finished, "tasks: \(h.engine.tasks)")
        // The old run's late login failure must not log out the new account.
        XCTAssertTrue(h.session.isLoggedIn)
        XCTAssertEqual(h.session.username, "20240002")
        XCTAssertNotNil(h.session.client)
        XCTAssertEqual(try task(h).status, .pending)

        let course = try await h.session.fetchCourses("新账号课程")
        XCTAssertEqual(course.kchId, "kc-default")
        let newQueries = await newMock.fetchQueries
        XCTAssertEqual(newQueries, ["新账号课程"])
        let errorMessages = h.logs.entries.filter { $0.level == .error }.map(\.message)
        XCTAssertFalse(errorMessages.contains { $0.contains("正在退出登录") }, "\(errorMessages)")
    }
}
