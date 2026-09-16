import Foundation
import Security

/// Keychain 读写：用于持久化外部服务密钥。
///
/// 弹窗策略：开发阶段应用为 adhoc 签名，每次重新编译签名都会变化，
/// 若条目 ACL 绑定创建者签名，则每次构建后首次读取都会要求输入密码。
/// 因此新建条目时设置「允许所有应用访问」（信任列表为空 + 无密码提示），
/// 换取免弹窗体验；条目本身仍加密存储于登录钥匙串。
/// 拿到 Developer ID 正式签名后可收紧回 `kSecAttrAccessible` 默认策略。
enum KeychainStore {
    enum Key: String {
        case ldfyAPIKey = "ldfy-api-key"
    }

    private static let service = "com.dai.quicktranslate"
    private static let account = "default"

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
            // 开发阶段免弹窗：条目允许所有应用读取（adhoc 签名每次构建都变，
            // 绑定签名的 ACL 会导致每次重新编译后首次翻译都要求输密码）。
            if let access = Self.trustAllAccess(label: key.rawValue) {
                create[kSecAttrAccess as String] = access
            }
            let addStatus = SecItemAdd(create as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError.osStatus(addStatus) }
            return
        }
        guard status == errSecSuccess else { throw KeychainError.osStatus(status) }
    }

    static func load(_ key: Key) throws -> String? {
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
        return value
    }

    /// 删除条目（若存在）。用于一次性迁移旧 ACL 条目。
    static func delete(_ key: Key) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// 「允许所有应用」的访问控制：空信任列表 = 任何应用可读，
    /// 无 secret requirement = 不弹密码框。
    /// 失败返回 nil（退回默认 ACL，仅损失免弹窗，不影响功能）。
    private static func trustAllAccess(label: String) -> SecAccess? {
        var access: SecAccess?
        let status = SecAccessCreate(label as CFString, nil, &access)
        guard status == errSecSuccess else { return nil }
        return access
    }
}

enum KeychainError: Error, Sendable {
    case osStatus(OSStatus)
}
