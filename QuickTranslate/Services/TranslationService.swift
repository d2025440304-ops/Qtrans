import Foundation

/// 翻译服务（ARCHITECTURE.md §4）。
///
/// 职责：语言检测、Provider 调用、错误映射、延迟统计。
/// 不依赖具体 Provider（依赖 `TranslationProvider` 协议，TRANSLATION.md §8）。
struct TranslationService: Sendable {
    private let provider: any TranslationProvider
    private let detector: LanguageDetector

    init(provider: any TranslationProvider = GoogleTranslateProvider(),
         detector: LanguageDetector = LanguageDetector()) {
        self.provider = provider
        self.detector = detector
    }

    /// 翻译文本。
    /// - Parameters:
    ///   - text: 原文
    ///   - targetLanguage: 目标语言 ISO 代码
    /// - Returns: 翻译结果（含延迟与检测到的源语言）
    /// - Throws: 网络/解析/空结果错误
    func translate(text: String, targetLanguage: String) async throws -> TranslationResult {
        let start = Date()
        let detected = detector.detect(text)
        let translated = try await provider.translate(text: text,
                                                      sourceLanguage: detected,
                                                      targetLanguage: targetLanguage)
        let latency = Date().timeIntervalSince(start)

        return TranslationResult(
            sourceText: text,
            sourceLanguage: detected ?? "auto",
            targetLanguage: targetLanguage,
            translatedText: translated,
            provider: provider.name,
            latency: latency,
            timestamp: start
        )
    }
}
