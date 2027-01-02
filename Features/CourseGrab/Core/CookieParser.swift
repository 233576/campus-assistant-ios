import Foundation

/// Parses the `name=value; name2=value2` form users copy from browser devtools
/// into Foundation cookies scoped to the configured server.
enum CookieParser {
    static func pairs(from raw: String) throws -> [(name: String, value: String)] {
        var result: [(name: String, value: String)] = []
        for segment in raw.split(separator: ";", omittingEmptySubsequences: true) {
            let token = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            guard let equals = token.firstIndex(of: "=") else {
                throw ElytraError(.cookieError, "Cookie 格式无效：每段应为 name=value")
            }
            let name = token[..<equals].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = token[token.index(after: equals)...].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                throw ElytraError(.cookieError, "Cookie 名称不能为空")
            }
            result.append((name, value))
        }
        guard !result.isEmpty else {
            throw ElytraError(.cookieError, "请输入 Cookie")
        }
        return result
    }

    static func cookies(from raw: String, for url: URL) throws -> [HTTPCookie] {
        guard let host = url.host, !host.isEmpty else {
            throw ElytraError(.cookieError, "Cookie 需要有效的主机地址")
        }
        let parsed = try pairs(from: raw)
        let expires = Date(timeIntervalSinceNow: 24 * 60 * 60)
        return try parsed.map { pair in
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: pair.name,
                .value: pair.value,
                .domain: host,
                .path: "/",
                .version: "0",
                .discard: "TRUE",
                .expires: expires
            ]
            if url.scheme?.lowercased() == "https" {
                properties[.secure] = "TRUE"
            }
            guard let cookie = HTTPCookie(properties: properties) else {
                throw ElytraError(.cookieError, "无法解析 Cookie：\(pair.name)")
            }
            return cookie
        }
    }
}
