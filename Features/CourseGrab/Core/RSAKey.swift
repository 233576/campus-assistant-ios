import Foundation
import Security

/// RSA PKCS#1 v1.5 encryption compatible with the JwXk login form.
///
/// The server hands out base64-encoded modulus/exponent bytes. Security.framework
/// accepts RSA public keys as PKCS#1 DER (`RSAPublicKey`: SEQUENCE of two
/// INTEGERs), so that tiny wrapper is assembled here and the encryption itself
/// is performed by the system implementation.
enum RSAKey {
    static func encrypt(
        password: String,
        modulusBase64: String,
        exponentBase64: String
    ) throws -> String {
        guard let modulus = Data(base64Encoded: modulusBase64, options: .ignoreUnknownCharacters),
              let exponent = Data(base64Encoded: exponentBase64, options: .ignoreUnknownCharacters)
        else {
            throw ElytraError(.base64Decode, "无法解码 RSA 公钥参数")
        }
        guard let der = externalRepresentation(modulus: modulus, exponent: exponent) else {
            throw ElytraError(.rsa, "RSA 公钥参数无效")
        }

        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic
        ]
        var keyError: Unmanaged<CFError>?
        guard let publicKey = SecKeyCreateWithData(
            der as CFData,
            attributes as CFDictionary,
            &keyError
        ) else {
            let detail = keyError.map { ($0.takeRetainedValue() as Error).localizedDescription }
            throw ElytraError(.rsa, "无法构造 RSA 公钥" + (detail.map { "：\($0)" } ?? ""))
        }

        let plaintext = Data(password.utf8)
        var encryptError: Unmanaged<CFError>?
        guard let encrypted = SecKeyCreateEncryptedData(
            publicKey,
            SecKeyAlgorithm.rsaEncryptionPKCS1,
            plaintext as CFData,
            &encryptError
        ) else {
            let detail = encryptError.map { ($0.takeRetainedValue() as Error).localizedDescription }
            throw ElytraError(.rsa, "RSA 加密失败" + (detail.map { "：\($0)" } ?? ""))
        }
        return (encrypted as Data).base64EncodedString()
    }

    /// Wraps raw big-endian modulus/exponent bytes as PKCS#1 `RSAPublicKey`.
    static func externalRepresentation(modulus: Data, exponent: Data) -> Data? {
        let normalizedModulus = integerBytes(modulus)
        let normalizedExponent = integerBytes(exponent)
        guard let normalizedModulus, let normalizedExponent else { return nil }

        var rsaPublicKey = Data()
        rsaPublicKey.append(derInteger(normalizedModulus))
        rsaPublicKey.append(derInteger(normalizedExponent))
        return derWrap(tag: 0x30, rsaPublicKey)
    }

    private static func integerBytes(_ input: Data) -> Data? {
        var bytes = Data(input)
        while bytes.first == 0 {
            bytes.removeFirst()
        }
        return bytes.isEmpty ? nil : bytes
    }

    /// Positive DER INTEGER in two's-complement form.
    private static func derInteger(_ magnitude: Data) -> Data {
        var content = magnitude
        if let first = content.first, first & 0x80 != 0 {
            content.insert(0x00, at: content.startIndex)
        }
        return derWrap(tag: 0x02, content)
    }

    private static func derWrap(tag: UInt8, _ content: Data) -> Data {
        var result = Data([tag])
        result.append(derLength(content.count))
        result.append(content)
        return result
    }

    private static func derLength(_ length: Int) -> Data {
        if length < 0x80 { return Data([UInt8(length)]) }
        var value = length
        var bytes: [UInt8] = []
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }
}
