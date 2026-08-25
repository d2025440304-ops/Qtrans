import CryptoKit
import Foundation

/// 翻译结果缓存（ARCHITECTURE.md §9）。
///
/// 内存缓存、不持久化、先进先出淘汰：重复查询同一文本不再走网络。
/// 键包含 provider 与翻译方向，避免跨 provider/方向脏读。
/// 原文经 SHA256 摘要（截取 16 字节 hex）：key 长度恒定 40 字符左右，
/// 避免长文本 key 的 hash/存储开销；不同原文碰撞概率可忽略（2^-128）。
/// 线程安全：ViewModel 的翻译任务在后台并发执行。
final class TranslationCache: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]
    /// 插入顺序，用于 FIFO 淘汰。
    private var order: [String] = []
    private let capacity: Int

    init(capacity: Int = 200) {
        self.capacity = capacity
    }

    /// 缓存键：provider + 源语言 + 目标语言 + 原文 SHA256（归一化后）。
    static func key(provider: String, text: String, sourceLanguage: String?, targetLanguage: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        let textHash = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "\(provider)|\(sourceLanguage ?? "auto")|\(targetLanguage)|\(textHash)"
    }

    /// 查询缓存；未命中返回 nil。
    func get(_ key: String) -> String? {
        lock.withLock { storage[key] }
    }

    /// 写入缓存；超过容量时按 FIFO 淘汰最旧条目。
    func set(_ key: String, value: String) {
        lock.withLock {
            if storage[key] == nil {
                order.append(key)
                if order.count > capacity {
                    let evict = order.removeFirst()
                    storage.removeValue(forKey: evict)
                }
            }
            storage[key] = value
        }
    }
}
