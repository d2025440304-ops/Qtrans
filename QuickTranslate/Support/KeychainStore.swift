import Foundation
import Security

/// Keychain 读写：用于持久化外部服务密钥。
///
/// 读取结果在进程内缓存：翻译请求每次都会查询密钥，重复调用 Keychain
/// 既增加延迟，也会在开发签名变化后反复触发系统密码框。
/// 缓存不落盘，`save` / `delete` 会同步更新。
enum KeychainStore {
    enum Key: String {
        case ldfyAPIKey = "ldfy-api-key"
    }

    private static let service = "com.dai.quicktranslate"
    private static let account = "default"
    private static let cache = SecretCache()

    static func save(_ value: String, for key: Key) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: key.rawValue,
        ]
        let attrs: [String: Any] = [kSecValueData as String: data]

        let status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var create = query
            create[kSecValueData as String] = data
            let addStatus = SecItemAdd(create as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError.osStatus(addStatus) }
            cache.store(value, for: key)
            return
        }
        guard status == errSecSuccess else { throw KeychainError.osStatus(status) }
        cache.store(value, for: key)
    }

    static func load(_ key: Key) throws -> String? {
        if let cached = cache.value(for: key) {
            return cached
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.osStatus(status) }
        guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        cache.store(value, for: key)
        return value
    }

    /// 删除条目（若存在）。
    static func delete(_ key: Key) {
        cache.remove(key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// 密钥内存缓存：Keychain API 是线程安全的，缓存同样需要锁保护。
private final class SecretCache: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [KeychainStore.Key: String] = [:]

    func value(for key: KeychainStore.Key) -> String? {
        lock.withLock { values[key] }
    }

    func store(_ value: String, for key: KeychainStore.Key) {
        lock.withLock { values[key] = value }
    }

    func remove(_ key: KeychainStore.Key) {
        _ = lock.withLock { values.removeValue(forKey: key) }
    }
}

enum KeychainError: Error, Sendable {
    case osStatus(OSStatus)
}
