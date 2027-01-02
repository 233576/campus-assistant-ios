import Foundation
import Combine

/// Single in-memory user session. A port of the Flutter app's `AppSession`:
/// - no credentials or cookies are persisted by this type;
/// - `initialize()` runs lazily and at most once per successful client epoch;
/// - concurrent callers share one in-flight initialization;
/// - logout/reinit invalidate older async completions via a generation token;
/// - the next login can wait for older requests to drain before binding.
@MainActor
final class AppSession: ObservableObject {
    @Published private(set) var username: String?
    @Published private(set) var inited = false
    @Published private(set) var client: (any CourseService)?

    /// Identity of the current account binding. Auto-grab runs capture this
    /// token so a stale run can never log out a newer session.
    private(set) var bindingID: UUID?
    private var initFuture: Task<Void, Error>?
    private var initToken: UUID?
    private var generation = 0
    private var activeRequests = 0
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    nonisolated init() {}

    var isLoggedIn: Bool { username != nil }

    /// Binds a newly built, already authenticated client.
    func attachClient(username: String, client: any CourseService) {
        generation += 1
        bindingID = UUID()
        self.username = username
        self.client = client
        inited = false
        initFuture = nil
        initToken = nil
    }

    /// Discards the client and all login state immediately. Requests already
    /// in flight still count toward `waitForIdle()` until they finish.
    func logout() {
        generation += 1
        bindingID = nil
        client = nil
        username = nil
        inited = false
        initFuture = nil
        initToken = nil
    }

    /// Completes once every request issued through this session has drained.
    func waitForIdle() async {
        if activeRequests == 0 { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            idleWaiters.append(continuation)
        }
    }

    /// Runs init at most once for the current client. On failure the cached
    /// task is cleared so a later call can retry.
    func ensureInit() async throws {
        guard let client else { throw SessionError.notLoggedIn }
        if inited { return }
        if let pending = initFuture {
            try await tracked { try await pending.value }
            return
        }

        let generation = self.generation
        let token = UUID()
        let task = Task { @MainActor [weak self] in
            do {
                try await client.initialize()
                guard let self else { throw CancellationError() }
                try self.finishInit(client: client, generation: generation, token: token)
            } catch {
                if let self, self.generation == generation, self.initToken == token {
                    self.initFuture = nil
                    self.initToken = nil
                }
                throw error
            }
        }
        initFuture = task
        initToken = token
        try await tracked { try await task.value }
    }

    private func finishInit(
        client: any CourseService,
        generation: Int,
        token: UUID
    ) throws {
        guard self.generation == generation,
              self.initToken == token,
              self.client === client
        else {
            throw SessionError.sessionChanged
        }
        inited = true
    }

    /// Invalidates the cached course-selection context and initializes again.
    func reinit() async throws {
        guard client != nil else { throw SessionError.notLoggedIn }
        generation += 1
        inited = false
        initFuture = nil
        initToken = nil
        try await ensureInit()
    }

    func fetchCourses(_ query: String) async throws -> Course {
        try await tracked {
            guard let client = self.client else { throw SessionError.notLoggedIn }
            let generation = self.generation
            try await self.ensureInit()
            try self.ensureCurrent(client, generation)
            let course = try await client.fetchCourses(query: query)
            try self.ensureCurrent(client, generation)
            return course
        }
    }

    func selectCourse(courseId: String, courseDoId: String) async throws -> SelectCourseResponse {
        try await tracked {
            guard let client = self.client else { throw SessionError.notLoggedIn }
            let generation = self.generation
            try await self.ensureInit()
            try self.ensureCurrent(client, generation)
            let response = try await client.selectCourse(courseId: courseId, courseDoId: courseDoId)
            try self.ensureCurrent(client, generation)
            return response
        }
    }

    func verifyLogin() async throws -> String {
        try await tracked {
            guard let client = self.client else { throw SessionError.notLoggedIn }
            let generation = self.generation
            let account = try await client.checkLogin()
            try self.ensureCurrent(client, generation)
            return account
        }
    }

    private func tracked<T>(_ operation: @MainActor () async throws -> T) async throws -> T {
        activeRequests += 1
        defer {
            activeRequests -= 1
            if activeRequests == 0 {
                let waiters = idleWaiters
                idleWaiters.removeAll()
                for waiter in waiters { waiter.resume() }
            }
        }
        return try await operation()
    }

    private func ensureCurrent(_ client: any CourseService, _ generation: Int) throws {
        guard self.generation == generation, self.client === client else {
            throw SessionError.sessionChanged
        }
    }
}
