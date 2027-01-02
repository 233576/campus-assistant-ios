import Foundation

/// Pure classification rules, ported from the Flutter app's grab_outcome.dart.
enum GrabPolicy {
    static func isAlreadySelected(_ response: SelectCourseResponse) -> Bool {
        response.flag != "1" && (response.msg ?? "").contains("只能选一个教学班")
    }

    static func classify(_ response: SelectCourseResponse) -> GrabOutcome {
        if response.flag == "1" { return .success }
        let message = response.msg ?? ""
        if isAlreadySelected(response) { return .alreadySelected }
        // Only the documented per-category limits are terminal. A broad
        // "超过" match is deliberately avoided: other server messages may
        // contain it and still be transient.
        if message.contains("超过体育分项") || message.contains("超过通识选修课") {
            return .giveUp
        }
        if message.contains("未开放选课") || message.contains("选课未开放") {
            return .notOpen
        }
        if message.contains("频率过高") || message.contains("操作频繁") {
            return .rateLimited
        }
        return .retry
    }

    static func classify(_ error: ElytraError) -> GrabErrorDisposition {
        switch error.kind {
        case .loginFailed: .loginExpired
        case .notyetStarted: .notOpen
        case .jxbNotFound: .noMatch
        case .network: .networkError
        case .missing, .rsa, .urlParseError, .base64Decode, .cookieError: .fatal
        }
    }

    /// Non-empty filters must never silently fall back to another teaching class.
    static func matchingClasses(in course: Course, filters: GrabFilters) -> [Jxb] {
        guard filters.isActive else { return course.jxb }
        return course.jxb.filter(filters.matches)
    }
}
