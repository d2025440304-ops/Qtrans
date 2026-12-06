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

    /// 默认 Provider 链：Google 立即发起，ldfy / MyMemory 依次延迟 250ms。
    /// 正常网络下首个成功即取消其余，避免为每次翻译发多个请求；
    /// Google 不可达时兜底仍能在 250ms 后接管（ADR-011）。
    static func makeDefaultProvider() -> any TranslationProvider {
        RaceProvider(
            [GoogleTranslateProvider(), LdfyTranslateProvider(), MyMemoryProvider()],
            hedgeDelay: .milliseconds(250)
        )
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
                timestamp: start,
                dictionary: nil
            )
        }

        let output = try await provider.translate(text: normalizedText,
                                                  sourceLanguage: effectiveSource,
                                                  targetLanguage: target)
        cache.set(cacheKey, value: output.text)
        let latency = Date().timeIntervalSince(start)

        return TranslationResult(
            sourceText: text,
            sourceLanguage: detected ?? "auto",
            targetLanguage: target,
            translatedText: output.text,
            provider: output.provider,
            latency: latency,
            timestamp: start,
            dictionary: output.dictionary
        )
    }

    /// 缓存条目数（设置页展示）。
    var cacheEntryCount: Int {
        cache.count
    }

    /// 清空翻译缓存。
    func clearCache() {
        cache.clear()
    }

    /// 自动选择目标语言：英文输入翻译成中文，其余（含中文）翻译成英文。
    static func autoTarget(for source: String?) -> String {
        source == "en" ? "zh-CN" : "en"
    }

    private static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: \.properties.isIdeographic)
    }
}
