import CryptoKit
import Foundation

enum SecureFileStoreError: Error {
    case unavailableStorage
    case missingKey
    case keySaveFailed
    case sealFailed
}

/// Application Support 下的 AES-GCM 加密文件。密钥只保存在 Keychain，不写入文件或偏好设置。
struct SecureFileStore: Sendable {
    let fileName: String
    let service: String
    let namespace: String

    init(fileName: String, service: String, namespace: String = "CampusAssistant") {
        self.fileName = fileName
        self.service = service
        self.namespace = namespace
    }

    private var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent(namespace, isDirectory: true).appendingPathComponent(fileName)
    }

    private var keyAccount: String {
        "securefile.\(fileName).key"
    }

    func save<T: Encodable>(_ value: T, encoder: JSONEncoder = JSONEncoder()) throws {
        let plaintext = try encoder.encode(value)
        let key = try keyForWriting()
        guard let sealed = try? AES.GCM.seal(plaintext, using: key),
              let combined = sealed.combined,
              let url = fileURL else {
            throw SecureFileStoreError.sealFailed
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try combined.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func load<T: Decodable>(_ type: T.Type, decoder: JSONDecoder = JSONDecoder()) -> T? {
        guard let url = fileURL,
              let combined = try? Data(contentsOf: url),
              let key = try? keyForReading(),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plaintext = try? AES.GCM.open(box, using: key) else {
            return nil
        }
        return try? decoder.decode(type, from: plaintext)
    }

    func delete() {
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        KeychainStore.delete(account: keyAccount, service: service)
    }

    private func keyForReading() throws -> SymmetricKey {
        guard let data = KeychainStore.loadData(account: keyAccount, service: service),
              data.count == 32 else {
            throw SecureFileStoreError.missingKey
        }
        return SymmetricKey(data: data)
    }

    private func keyForWriting() throws -> SymmetricKey {
        if let existing = try? keyForReading() {
            return existing
        }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        guard KeychainStore.saveData(data, account: keyAccount, service: service) else {
            throw SecureFileStoreError.keySaveFailed
        }
        return key
    }
}
