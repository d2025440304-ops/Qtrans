import Foundation

/// 翻译提供者协议（ARCHITECTURE.md §5，TRANSLATION.md §8）。
///
/// 具体 Provider 不污染 UI；TranslationService 只依赖此协议，
/// 便于比较 Accuracy/Speed/Cost/Reliability 并随时切换实现（ADR-011）。
protocol TranslationProvider: Sendable {
    /// 提供者标识（用于日志与缓存键）。
    var name: String { get }

    /// 翻译文本。
    /// - Parameters:
    ///   - text: 待翻译原文
    ///   - sourceLanguage: 源语言 ISO 代码；nil 表示自动检测
    ///   - targetLanguage: 目标语言 ISO 代码
    /// - Returns: 译文；单词输入时同时带回词典（同一次请求）
    /// - Throws: 网络/解析错误（由具体实现决定）
    func translate(
        text: String,
        sourceLanguage: String?,
        targetLanguage: String
    ) async throws -> ProviderOutput
}
