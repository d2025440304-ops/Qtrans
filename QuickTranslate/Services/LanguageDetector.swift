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
        return isoCode(for: language)
    }

    /// 将 NLLanguage 映射为 ISO 语言代码（Google API 兼容）。
    private func isoCode(for language: NLLanguage) -> String? {
        switch language {
        case .english: return "en"
        case .simplifiedChinese: return "zh-CN"
        case .traditionalChinese: return "zh-TW"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        case .russian: return "ru"
        case .italian: return "it"
        case .portuguese: return "pt"
        default: return nil
        }
    }
}
