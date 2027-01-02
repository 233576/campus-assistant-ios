import Foundation

/// Error categories mirror the Rust core's error kinds so they stay searchable
/// and actionable in the in-app log.
enum ElytraErrorKind: String, Sendable, CaseIterable {
    case loginFailed = "loginFailed"
    case notyetStarted = "notyetStarted"
    case jxbNotFound = "jxbNotFound"
    case network = "network"
    case missing = "missing"
    case rsa = "rsa"
    case urlParseError = "urlParseError"
    case base64Decode = "base64Decode"
    case cookieError = "cookieError"
}

struct ElytraError: Error, LocalizedError, Equatable, Sendable {
    let kind: ElytraErrorKind
    let message: String

    init(_ kind: ElytraErrorKind, _ message: String) {
        self.kind = kind
        self.message = message
    }

    var errorDescription: String? { message }

    /// Stable format used by the login screen: 错误（kind）：message
    var inlineDescription: String { "错误（\(kind.rawValue)）：\(message)" }
}

enum SessionError: Error, LocalizedError, Equatable, Sendable {
    case notLoggedIn
    case sessionChanged
    case emptyQuery

    var errorDescription: String? {
        switch self {
        case .notLoggedIn: "尚未登录，请先登录账号"
        case .sessionChanged: "登录状态已变化，请重试"
        case .emptyQuery: "请输入课程关键字或教学班号"
        }
    }
}
