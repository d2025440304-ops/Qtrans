import Foundation

/// 翻译结果（TRANSLATION.md §11）。
struct TranslationResult: Sendable, Equatable {
    let sourceText: String
    let sourceLanguage: String
    let targetLanguage: String
    let translatedText: String
    let provider: String
    let latency: TimeInterval
    let timestamp: Date
}

/// 单词模式的词典条目（PRODUCT.md 场景 C）。
///
/// 由 `DictionaryService` 异步增强到译文之后，缺失时为 nil，
/// 不阻塞主翻译路径（速度优先，PRODUCT.md §5）。
struct DictionaryEntry: Sendable, Equatable {
    /// 按词性分组的释义组，顺序即服务端频率序（核心释义在前）。
    struct Sense: Sendable, Equatable {
        /// 已本地化的词性（名词/动词/…），无法识别时保留原文。
        let partOfSpeech: String
        /// 该词性下的释义列表。
        let meanings: [String]
    }

    /// 源词发音：英文为 IPA 音标（如 "həˈlō"），中文为拼音。
    /// 来自 gtx 句段数组末尾的罗马音段（`dt=rm`），无则 nil。
    let phonetic: String?
    let senses: [Sense]

    /// 是否有可展示内容（音标或释义组任一存在即可渲染卡片）。
    var isEmpty: Bool {
        senses.isEmpty && (phonetic ?? "").isEmpty
    }
}

/// 翻译错误。对外只暴露可理解的错误，不泄露原始错误码（TRANSLATION.md §12）。
enum TranslationError: Error, Equatable, Sendable {
    /// 网络失败/超时/非 200。
    case network
    /// 服务返回空结果。
    case emptyResult
    /// 响应格式无法解析。
    case invalidResponse
}
