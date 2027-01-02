import Foundation

/// A deployment of the JwXk (ZhengFang) course-selection service.
struct Endpoint: Identifiable, Hashable, Sendable {
    let label: String
    let url: String

    var id: String { url }

    static let primary = Endpoint(label: "默认", url: "http://jw.lingnan.edu.cn")
    static let secondary = Endpoint(label: "备用", url: "http://10.10.10.19")
    static let presets: [Endpoint] = [primary, secondary]

    static func custom(_ raw: String) throws -> Endpoint {
        Endpoint(label: "自定义", url: try normalizedURLString(raw))
    }

    /// Trims the input, validates an http(s) URL with a host and no query or
    /// fragment, and drops trailing slashes.
    static func normalizedURLString(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw EndpointValidationError.empty }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              components.query == nil, components.fragment == nil
        else {
            throw EndpointValidationError.invalid
        }
        var normalized = trimmed
        while normalized.hasSuffix("/") && normalized.count > 1 {
            normalized.removeLast()
        }
        // Reject a bare scheme such as "http://" that URLComponents may repair.
        guard let after = URLComponents(string: normalized), after.host == host else {
            throw EndpointValidationError.invalid
        }
        return normalized
    }
}

enum EndpointValidationError: LocalizedError, Equatable, Sendable {
    case empty
    case invalid

    var errorDescription: String? {
        switch self {
        case .empty: "请输入服务器地址"
        case .invalid: "请输入完整的 HTTP 或 HTTPS 服务器地址（不含查询参数）"
        }
    }
}

struct Course: Identifiable, Hashable, Codable, Sendable {
    let xkkzId: String
    let kchId: String
    let jxb: [Jxb]

    var id: String { kchId + "\u{0}" + xkkzId }
}

struct Jxb: Identifiable, Hashable, Codable, Sendable {
    let jxbId: String
    let doId: String
    let jsxx: String
    let sksj: String

    var id: String { jxbId + "\u{0}" + doId }
}

struct SelectCourseResponse: Decodable, Equatable, Sendable {
    let flag: String
    let msg: String?

    var isSuccess: Bool { flag == "1" }
}

/// How one keyword task reacts to a selection response (port of grab_outcome.dart).
enum GrabOutcome: Equatable, Sendable {
    case success
    case alreadySelected
    case giveUp
    case notOpen
    case rateLimited
    case retry
}

/// How the worker reacts to an error raised by the session/client.
enum GrabErrorDisposition: Equatable, Sendable {
    case loginExpired
    case notOpen
    case noMatch
    case networkError
    case fatal
}

enum RetryReason: Equatable, Sendable {
    case polling
    case rateLimited
    case network
}

struct RetrySettings: Equatable, Sendable {
    var baseMilliseconds: Int

    init(ms: Int = 100) { baseMilliseconds = ms }

    static let minimumMilliseconds = 100
    static let maximumMilliseconds = 30_000
    static let rateLimitBackoffStart = 500
    static let rateLimitBackoffCap = 5_000
    static let networkBackoffStart = 1_000
    static let networkBackoffCap = 8_000

    var clampedBase: Int {
        min(max(baseMilliseconds, Self.minimumMilliseconds), Self.maximumMilliseconds)
    }

    /// Port of `_backoffDelayMs` from auto_grab_tab.dart:
    /// start = max(base, minimum), then double up to `exponent` times,
    /// never exceeding max(base, cap).
    static func backoffDelay(
        base: Int,
        minimum: Int,
        cap: Int,
        streak: Int
    ) -> Int {
        let effectiveBase = min(max(base, minimumMilliseconds), maximumMilliseconds)
        var delay = max(effectiveBase, minimum)
        let effectiveCap = max(effectiveBase, cap)
        let exponent = streak <= 1 ? 0 : min(streak - 1, 6)
        if delay >= effectiveCap { return effectiveCap }
        for _ in 0..<exponent {
            let (doubled, overflow) = delay.multipliedReportingOverflow(by: 2)
            delay = overflow ? Int.max : doubled
            if delay >= effectiveCap { return effectiveCap }
        }
        return min(delay, effectiveCap)
    }

    func delayMilliseconds(reason: RetryReason, streak: Int) -> Int {
        let base = clampedBase
        switch reason {
        case .polling:
            return base
        case .rateLimited:
            return Self.backoffDelay(
                base: base,
                minimum: Self.rateLimitBackoffStart,
                cap: Self.rateLimitBackoffCap,
                streak: streak
            )
        case .network:
            return Self.backoffDelay(
                base: base,
                minimum: Self.networkBackoffStart,
                cap: Self.networkBackoffCap,
                streak: streak
            )
        }
    }
}

struct GrabFilters: Equatable, Sendable {
    let teacher: String?
    let time: String?

    var isActive: Bool { teacher != nil || time != nil }

    func matches(_ classSection: Jxb) -> Bool {
        if let teacher, !classSection.jsxx.contains(teacher) { return false }
        if let time, !classSection.sksj.contains(time) { return false }
        return true
    }
}

enum GrabStrategy: String, CaseIterable, Identifiable, Sendable {
    case parallel
    case sequential

    var id: String { rawValue }
    var label: String { self == .parallel ? "并行" : "按顺序" }
    var explanation: String {
        self == .parallel ? "多个任务同时查询" : "按列表顺序逐个执行，各任务独立结算"
    }
}

enum KeywordStatus: String, Equatable, Sendable {
    case pending
    case running
    case success
    case giveUp
    case failed

    var isSettled: Bool { self == .success || self == .giveUp }
}

/// One keyword plus its filters and live progress. Owned by AutoGrabEngine.
struct KeywordTaskState: Identifiable, Equatable, Sendable {
    let id: UUID
    var keyword: String
    var teacher: String?
    var time: String?
    var status: KeywordStatus = .pending
    var note: String = ""
    var attempts: Int = 0
    var retryReason: RetryReason = .polling
    var backoffStreak: Int = 0

    init(
        id: UUID = UUID(),
        keyword: String,
        teacher: String? = nil,
        time: String? = nil
    ) {
        self.id = id
        self.keyword = keyword
        self.teacher = Self.normalized(teacher)
        self.time = Self.normalized(time)
    }

    var filters: GrabFilters { GrabFilters(teacher: teacher, time: time) }

    var hasFilters: Bool { filters.isActive }

    private static func normalized(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }
}
