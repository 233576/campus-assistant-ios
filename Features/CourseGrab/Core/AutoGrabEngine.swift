import Foundation
import Combine

/// Auto-grab worker. Main-actor state plus structured child tasks; each child
/// owns one keyword and awaits session calls concurrently (parallel strategy)
/// or in list order (sequential strategy).
///
/// Behaviour mirrors `auto_grab_tab.dart`:
/// - tasks run until success / give-up / cancellation;
/// - an empty unfiltered result keeps polling, while a non-empty filter with no
///   match gives up (never silently picks an unfiltered class);
/// - errors are classified per keyword (polling, rate-limit backoff, network
///   backoff, terminal give-up);
/// - a rate limit defers every task in the run via one shared deadline;
/// - success and give-up responses that arrive during cancellation still
///   settle their keyword;
/// - login expiry stops the run, resets unfinished tasks, then logs out.
@MainActor
final class AutoGrabEngine: ObservableObject {
    private let session: AppSession
    private let logs: LogStore

    @Published private(set) var tasks: [KeywordTaskState] = []
    @Published private(set) var running = false
    @Published private(set) var cancelling = false
    @Published private(set) var strategy: GrabStrategy = .parallel
    @Published private(set) var retryBaseMilliseconds = 100

    private var runTask: Task<Void, Never>?
    private var currentRunID: UUID?
    private var runSessionID: UUID?
    private var loginExpired = false
    private var rateLimitedUntil: Date?

    nonisolated init(session: AppSession, logs: LogStore) {
        self.session = session
        self.logs = logs
    }

    // MARK: - Keyword list

    /// Adds a keyword unless the exact keyword + filter combination exists.
    @discardableResult
    func addTask(keyword: String, teacher: String? = nil, time: String? = nil) -> Bool {
        guard !running else { return false }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let candidate = KeywordTaskState(keyword: trimmed, teacher: teacher, time: time)
        if tasks.contains(where: {
            $0.keyword == candidate.keyword &&
            $0.teacher == candidate.teacher &&
            $0.time == candidate.time
        }) {
            return false
        }
        tasks.append(candidate)
        return true
    }

    func removeTask(id: UUID) {
        guard !running else { return }
        tasks.removeAll { $0.id == id }
    }

    // MARK: - Lifecycle

    /// Starts a fresh run. Returns false when there is nothing to run, a run is
    /// already active, or the user is logged out.
    @discardableResult
    func start(strategy: GrabStrategy = .parallel, retryIntervalMs: Int = 100) -> Bool {
        guard !running, !tasks.isEmpty, session.isLoggedIn else { return false }
        self.strategy = strategy
        retryBaseMilliseconds = RetrySettings(ms: retryIntervalMs).clampedBase
        let runID = UUID()
        currentRunID = runID
        runSessionID = session.bindingID
        loginExpired = false
        rateLimitedUntil = nil
        cancelling = false
        running = true
        for index in tasks.indices {
            tasks[index].status = .pending
            tasks[index].note = ""
            tasks[index].attempts = 0
            tasks[index].retryReason = .polling
            tasks[index].backoffStreak = 0
        }
        runTask = Task { [weak self] in
            await self?.executeRun(runID: runID, strategy: strategy)
        }
        return true
    }

    /// Requests cooperative cancellation. In-flight requests are allowed to
    /// finish; their retry outcomes cannot update tasks, while success and
    /// give-up outcomes still settle the task that received them.
    func cancel() {
        guard running, !cancelling else { return }
        cancelling = true
        for index in tasks.indices where !tasks[index].status.isSettled {
            tasks[index].status = .running
            tasks[index].note = "停止中，正在等待已发送的请求结束..."
        }
        // Deliberately do not cancel `runTask`: doing so would also cancel the
        // child URLSession requests. The flag above stops new attempts and
        // wakes the sliced sleeps, while an already-sent select request may
        // still settle its keyword with a success or give-up response.
    }

    private func executeRun(runID: UUID, strategy: GrabStrategy) async {
        let ids = tasks.map(\.id)
        switch strategy {
        case .parallel:
            await withTaskGroup(of: Void.self) { group in
                for id in ids {
                    group.addTask { @MainActor [weak self] in
                        await self?.runKeyword(id: id, runID: runID)
                    }
                }
                await group.waitForAll()
            }
        case .sequential:
            for id in ids {
                if Task.isCancelled || !isActive(runID) { break }
                await runKeyword(id: id, runID: runID)
            }
        }
        finishRun(runID: runID)
    }

    private func finishRun(runID: UUID) {
        guard currentRunID == runID else { return }
        for index in tasks.indices where !tasks[index].status.isSettled {
            tasks[index].status = .pending
            tasks[index].note = ""
        }
        let expired = loginExpired
        let expiredSessionID = runSessionID
        running = false
        cancelling = false
        runTask = nil
        currentRunID = nil
        runSessionID = nil
        rateLimitedUntil = nil
        loginExpired = false
        // A manual logout (or a new account bound while the old run was
        // draining) must not be followed by a stale logout of someone else's
        // fresh session.
        if expired, let expiredSessionID, session.bindingID == expiredSessionID {
            logs.error("检测到登录失效，正在退出登录...")
            session.logout()
        }
    }

    private func isCurrent(_ runID: UUID) -> Bool {
        running && currentRunID == runID
    }

    private func isActive(_ runID: UUID) -> Bool {
        isCurrent(runID) && !cancelling && !loginExpired
    }

    private func markLoginExpired(runID: UUID) {
        guard isCurrent(runID), !loginExpired else { return }
        logs.error("检测到登录失效，等待已发送的请求结束后退出登录...")
        loginExpired = true
        // Keep in-flight requests alive so they can drain before logout,
        // matching the reference worker's cooperative cancellation.
    }

    // MARK: - Keyword loop

    private func runKeyword(id: UUID, runID: UUID) async {
        while !Task.isCancelled,
              isActive(runID),
              let index = tasks.firstIndex(where: { $0.id == id }),
              !tasks[index].status.isSettled {
            await waitForRateLimit(runID: runID)
            guard !Task.isCancelled,
                  isActive(runID),
                  let current = tasks.firstIndex(where: { $0.id == id }),
                  !tasks[current].status.isSettled
            else { break }

            let reason = await attempt(id: id, runID: runID)
            guard let reason,
                  !Task.isCancelled,
                  isActive(runID),
                  let finished = tasks.firstIndex(where: { $0.id == id }),
                  !tasks[finished].status.isSettled
            else { break }

            recordRetryReason(id: id, reason: reason)
            guard let updated = tasks.firstIndex(where: { $0.id == id }) else { break }
            let task = tasks[updated]
            let settings = RetrySettings(ms: retryBaseMilliseconds)
            let delay = settings.delayMilliseconds(
                reason: task.retryReason,
                streak: task.backoffStreak
            )
            if reason == .rateLimited {
                let until = Date().addingTimeInterval(Double(delay) / 1_000)
                if let existing = rateLimitedUntil {
                    rateLimitedUntil = max(existing, until)
                } else {
                    rateLimitedUntil = until
                }
            }
            await sleep(milliseconds: delay, runID: runID)
        }
    }

    private func recordRetryReason(id: UUID, reason: RetryReason) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        if reason == .polling {
            tasks[index].retryReason = .polling
            tasks[index].backoffStreak = 0
        } else if tasks[index].retryReason == reason {
            tasks[index].backoffStreak += 1
        } else {
            tasks[index].retryReason = reason
            tasks[index].backoffStreak = 1
        }
    }

    private func waitForRateLimit(runID: UUID) async {
        while !Task.isCancelled, isActive(runID) {
            guard let until = rateLimitedUntil else { return }
            let remaining = Int(ceil(until.timeIntervalSinceNow * 1_000))
            if remaining <= 0 { return }
            await sleep(milliseconds: remaining, runID: runID)
        }
    }

    /// Sleeps in short slices so cancellation and the shared rate-limit gate
    /// are observed promptly even for long backoffs.
    private func sleep(milliseconds: Int, runID: UUID) async {
        var remaining = max(milliseconds, 0)
        while remaining > 0 {
            if Task.isCancelled || !isActive(runID) { return }
            let slice = min(remaining, 100)
            try? await Task.sleep(nanoseconds: UInt64(slice) * 1_000_000)
            remaining -= slice
        }
    }

    // MARK: - One attempt

    private func attempt(id: UUID, runID: UUID) async -> RetryReason? {
        guard let index = tasks.firstIndex(where: { $0.id == id }), isActive(runID) else {
            return nil
        }
        tasks[index].status = .running
        tasks[index].note = "查询中..."
        tasks[index].attempts += 1
        let snapshot = tasks[index]
        let attempts = snapshot.attempts

        do {
            let course = try await session.fetchCourses(snapshot.keyword)
            guard !Task.isCancelled, isActive(runID) else { return nil }
            logs.info(
                "Course fetched: keyword=\"\(snapshot.keyword)\", kchId=\(course.kchId), jxb_count=\(course.jxb.count)"
            )

            let candidates = GrabPolicy.matchingClasses(in: course, filters: snapshot.filters)
            if candidates.isEmpty {
                if snapshot.hasFilters {
                    updateTask(
                        id: id, runID: runID, status: .giveUp,
                        note: "未找到符合筛选条件的教学班，已停止"
                    )
                    return nil
                }
                updateTask(
                    id: id, runID: runID, status: .running,
                    note: "暂无教学班，重试中（第 \(attempts) 次）"
                )
                return .polling
            }

            for section in candidates {
                guard !Task.isCancelled, isActive(runID) else { return nil }
                let result = await trySection(
                    id: id, runID: runID, snapshot: snapshot, course: course, section: section
                )
                switch result {
                case .success, .giveUp, .cancelled:
                    return nil
                case .notOpen:
                    updateTask(
                        id: id, runID: runID, status: .running,
                        note: "选课尚未开放，继续轮询（第 \(attempts) 次）"
                    )
                    return .polling
                case .rateLimited:
                    updateTask(
                        id: id, runID: runID, status: .running,
                        note: "服务器限流，短暂退避后重试（第 \(attempts) 次）"
                    )
                    return .rateLimited
                case .networkError:
                    updateTask(
                        id: id, runID: runID, status: .failed,
                        note: "网络异常，短暂退避后重试（第 \(attempts) 次）"
                    )
                    return .network
                case .retry:
                    continue
                }
            }

            updateTask(
                id: id, runID: runID, status: .running,
                note: "匹配 \(candidates.count) 个教学班，重试中（第 \(attempts) 次）"
            )
            return .polling
        } catch let error as ElytraError {
            let disposition = GrabPolicy.classify(error)
            if disposition == .loginExpired {
                markLoginExpired(runID: runID)
                return nil
            }
            guard !Task.isCancelled, isActive(runID) else { return nil }
            logs.error("Auto-grab error: keyword=\"\(snapshot.keyword)\", \(error.message)")
            switch disposition {
            case .loginExpired:
                markLoginExpired(runID: runID)
                return nil
            case .notOpen:
                updateTask(
                    id: id, runID: runID, status: .running,
                    note: "选课尚未开放，继续轮询（第 \(attempts) 次）"
                )
                return .polling
            case .networkError:
                updateTask(
                    id: id, runID: runID, status: .failed,
                    note: "网络错误：\(error.message)（第 \(attempts) 次，将重试）"
                )
                return .network
            case .noMatch:
                updateTask(
                    id: id, runID: runID, status: .giveUp,
                    note: "未找到对应课程或教学班，已停止"
                )
                return nil
            case .fatal:
                updateTask(
                    id: id, runID: runID, status: .giveUp,
                    note: "无法继续：\(error.message)（已停止）"
                )
                return nil
            }
        } catch is SessionError {
            // The session was invalidated elsewhere; leave unfinished tasks
            // pending and let the run finish quietly.
            return nil
        } catch {
            guard !Task.isCancelled, isActive(runID) else { return nil }
            logs.error("Exception during grab: keyword=\"\(snapshot.keyword)\", error=\(error)")
            updateTask(
                id: id, runID: runID, status: .failed,
                note: "错误：\(error.localizedDescription)（第 \(attempts) 次，将重试）"
            )
            return .network
        }
    }

    private enum SectionResult {
        case success
        case giveUp
        case notOpen
        case retry
        case rateLimited
        case networkError
        case cancelled
    }

    private func trySection(
        id: UUID,
        runID: UUID,
        snapshot: KeywordTaskState,
        course: Course,
        section: Jxb
    ) async -> SectionResult {
        let attempts = snapshot.attempts
        do {
            let response = try await session.selectCourse(
                courseId: course.kchId, courseDoId: section.doId
            )
            logs.info(
                "SelectCourseResponse: keyword=\"\(snapshot.keyword)\", jxbId=\(section.jxbId), flag=\(response.flag), msg=\(response.msg ?? "null")"
            )
            let outcome = GrabPolicy.classify(response)
            let alreadySelected = GrabPolicy.isAlreadySelected(response)

            // A response received during cancellation may still settle a task.
            if alreadySelected && snapshot.hasFilters {
                updateTask(
                    id: id, runID: runID, status: .giveUp,
                    note: "课程已有教学班，无法确认是否符合筛选条件，已停止",
                    allowAfterCancel: true
                )
                return .giveUp
            }

            switch outcome {
            case .success, .alreadySelected:
                let message = response.flag == "1" ? "选课成功" : (response.msg ?? "未知结果")
                updateTask(
                    id: id, runID: runID, status: .success,
                    note: "\(section.jsxx) - \(message)",
                    allowAfterCancel: true
                )
                return .success
            case .giveUp:
                updateTask(
                    id: id, runID: runID, status: .giveUp,
                    note: "\(section.jsxx) - 无法选择（第 \(attempts) 次）",
                    allowAfterCancel: true
                )
                return .giveUp
            case .notOpen, .rateLimited, .retry:
                guard !Task.isCancelled, isActive(runID) else { return .cancelled }
                switch outcome {
                case .notOpen: return .notOpen
                case .rateLimited: return .rateLimited
                default: return .retry
                }
            }
        } catch let error as ElytraError {
            let disposition = GrabPolicy.classify(error)
            if disposition == .loginExpired {
                markLoginExpired(runID: runID)
                return .cancelled
            }
            guard !Task.isCancelled, isActive(runID) else { return .cancelled }
            logs.error(
                "SelectCourse error: keyword=\"\(snapshot.keyword)\", jxbId=\(section.jxbId), \(error.message)"
            )
            switch disposition {
            case .loginExpired:
                markLoginExpired(runID: runID)
                return .cancelled
            case .notOpen:
                return .notOpen
            case .networkError:
                return .networkError
            case .noMatch, .fatal:
                updateTask(
                    id: id, runID: runID, status: .giveUp,
                    note: "无法继续：\(error.message)（已停止）"
                )
                return .giveUp
            }
        } catch is SessionError {
            return .cancelled
        } catch {
            guard !Task.isCancelled, isActive(runID) else { return .cancelled }
            logs.error(
                "SelectCourse exception: keyword=\"\(snapshot.keyword)\", jxbId=\(section.jxbId), error=\(error)"
            )
            return .networkError
        }
    }

    private func updateTask(
        id: UUID,
        runID: UUID,
        status: KeywordStatus,
        note: String,
        allowAfterCancel: Bool = false
    ) {
        guard isCurrent(runID), allowAfterCancel || isActive(runID),
              let index = tasks.firstIndex(where: { $0.id == id })
        else { return }
        tasks[index].status = status
        tasks[index].note = note
    }
}
