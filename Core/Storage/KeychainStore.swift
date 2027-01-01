import Foundation
import Security

/// 默认 App 访问组下的通用 Keychain 读写。业务模块使用各自的 account 命名空间。
enum KeychainStore {
    static let defaultService = "com.lnedu.campusassistant"

    @discardableResult
    static func save(_ value: String, account: String, service: String = defaultService) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        return saveData(data, account: account, service: service)
    }

    static func load(account: String, service: String = defaultService) -> String? {
        guard let data = loadData(account: account, service: service),
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    @discardableResult
    static func saveData(_ data: Data, account: String, service: String = defaultService) -> Bool {
        guard !data.isEmpty else {
            delete(account: account, service: service)
            return true
        }
        let query = baseQuery(account: account, service: service)
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func loadData(account: String, service: String = defaultService) -> Data? {
        var query = baseQuery(account: account, service: service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              !data.isEmpty else {
            return nil
        }
        return data
    }

    static func delete(account: String, service: String = defaultService) {
        SecItemDelete(baseQuery(account: account, service: service) as CFDictionary)
    }

    private static func baseQuery(account: String, service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
