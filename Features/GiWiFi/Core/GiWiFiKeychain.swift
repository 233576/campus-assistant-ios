import Foundation

/// 校园网模块的 Keychain 命名空间；凭证落在共享 KeychainStore 中，与洗衣机会话隔离。
enum GiWiFiKeychain {
    private static let legacyAccount = "giwifi-credentials"

    @discardableResult
    static func save(_ value: String, account: String = legacyAccount) -> Bool {
        KeychainStore.save(value, account: account)
    }

    static func load(account: String = legacyAccount) -> String? {
        KeychainStore.load(account: account)
    }

    static func delete(account: String = legacyAccount) {
        KeychainStore.delete(account: account)
    }
}
