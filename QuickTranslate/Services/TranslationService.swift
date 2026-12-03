import Foundation

/// 翻译服务（ARCHITECTURE.md §4）。
///
/// 职责：语言检测、Provider 调用、错误映射、延迟统计。
/// 不依赖具体 Provider（依赖 `TranslationProvider` 协议，TRANSLATION.md §8）。
struct TranslationService: Sendable {
    private let provider: any TranslationProvider
    private let detector: LanguageDetector
    private let slangExpander = SlangExpander()
    /// 内存缓存：重复查询不再走网络（ARCHITECTURE.md §9）。类引用随 struct 拷贝共享。
    private let cache = TranslationCache()

    /// 默认 Provider 链：并发竞争 ldfy/gtx/mobile/MyMemory，谁先成功用谁。
    /// ldfy key 缺失或上游不可用时，其余 Provider 自动接管。
    static func makeDefaultProvider() -> any TranslationProvider {
        RaceProvider([LdfyTranslateProvider(), GoogleTranslateProvider(), GoogleMobileTranslateProvider(), MyMemoryProvider()])
    }

    init(provider: any TranslationProvider = makeDefaultProvider(),
         detector: LanguageDetector = LanguageDetector()) {
        self.provider = provider
        self.detector = detector
    }

    /// 翻译文本。
    /// - Parameters:
    ///   - text: 原文
    ///   - targetLanguage: 目标语言 ISO 代码；nil 时根据检测结果自动选择
    /// - Returns: 翻译结果（含延迟与检测到的源语言）
    /// - Throws: 网络/解析/空结果错误
    func translate(text: String, targetLanguage: String? = nil) async throws -> TranslationResult {
        try Task.checkCancellation()
        let start = Date()
        let detected = detector.detect(text)
        try Task.checkCancellation()
        // 短口语英文（如 "i love u"）检测可能返回 nil；
        // 只要不含中日韩字符就按英文处理，保证展开缩写且目标语言为中文。
        let effectiveSource: String? = detected ?? (Self.containsCJK(text) ? nil : "en")
        let target = targetLanguage ?? Self.autoTarget(for: effectiveSource)
        // 英文口语缩写先恢复成规范拼写，提升翻译质量；非英文输入不改动。
        let normalizedText = effectiveSource == "en" ? slangExpander.expand(text) : text

        // 命中缓存直接返回，不发起网络请求。
        let cacheKey = TranslationCache.key(provider: provider.name, text: normalizedText,
                                            sourceLanguage: effectiveSource, targetLanguage: target)
        if let cached = cache.get(cacheKey) {
            return TranslationResult(
                sourceText: text,
                sourceLanguage: detected ?? "auto",
                targetLanguage: target,
                translatedText: cached,
                provider: provider.name,
                latency: Date().timeIntervalSince(start),
                timestamp: start
            )
        }

        let translated = try await provider.translate(text: normalizedText,
                                                      sourceLanguage: effectiveSource,
                                                      targetLanguage: target)
        cache.set(cacheKey, value: translated)
        let latency = Date().timeIntervalSince(start)

        return TranslationResult(
            sourceText: text,
            sourceLanguage: detected ?? "auto",
            targetLanguage: target,
            translatedText: translated,
            provider: provider.name,
            latency: latency,
            timestamp: start
        )
    }

    /// 自动选择目标语言：英文输入翻译成中文，其余（含中文）翻译成英文。
    static func autoTarget(for source: String?) -> String {
        source == "en" ? "zh-CN" : "en"
    }

    private static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: \.properties.isIdeographic)
    }
}
