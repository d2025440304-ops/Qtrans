import Foundation
import NaturalLanguage

/// 源语言检测（ADR-008）。
///
/// 使用系统 `NLLanguageRecognizer`（本地离线、零网络延迟、隐私优先）。
/// 返回 ISO 语言代码；无法识别时返回 nil（由 Provider 按 auto 处理）。
struct LanguageDetector: Sendable {
    /// 检测文本的源语言。
    /// - Returns: ISO 代码（如 "en"、"zh-CN"）；无法识别返回 nil。
    func detect(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        guard let language = recognizer.dominantLanguage else {
            return nil
        }
        return SupportedLanguage.code(for: language)
    }
}
