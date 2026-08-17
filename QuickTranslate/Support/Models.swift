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

/// 翻译错误。对外只暴露可理解的错误，不泄露原始错误码（TRANSLATION.md §12）。
enum TranslationError: Error, Equatable, Sendable {
    /// 网络失败/超时/非 200。
    case network
    /// 服务返回空结果。
    case emptyResult
    /// 响应格式无法解析。
    case invalidResponse
}
