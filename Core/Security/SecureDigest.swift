import CryptoKit
import Foundation

/// 通用摘要与表单编码原语。业务签名组合留在各模块内，不在这里混用。
enum SecureDigest {
    static func sha256Hex(_ raw: String) -> String {
        let digest = SHA256.hash(data: Data(raw.utf8))
        var out = ""
        out.reserveCapacity(64)
        for byte in digest {
            let hex = String(byte, radix: 16)
            if hex.count == 1 { out += "0" }
            out += hex
        }
        return out
    }

    /// application/x-www-form-urlencoded，空格编成 %20。
    static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._*")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func formBody(_ fields: [(String, String)]) -> Data {
        let body = fields
            .map { "\(formEncode($0.0))=\(formEncode($0.1))" }
            .joined(separator: "&")
        return Data(body.utf8)
    }
}
