import Foundation

/// 兜底 Provider：主备链（ADR-011 风险缓解）。
///
/// 依次尝试链上的 Provider，第一个成功的结果直接返回；
/// 全部失败时抛出主 Provider 的错误（用户看到的错误信息以主 Provider 为准）。
/// 取消信号透传，不做兜底（已取消的输入不应再发请求）。
///
/// 缓存键注意：`name` 拼接链上所有 Provider 名，保证换链后不读旧缓存。
struct FallbackProvider: TranslationProvider {
    let primary: any TranslationProvider
    let fallbacks: [any TranslationProvider]

    var name: String {
        ([primary] + fallbacks).map(\.name).joined(separator: "+")
    }

    init(primary: any TranslationProvider, fallbacks: [any TranslationProvider]) {
        self.primary = primary
        self.fallbacks = fallbacks
    }

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        // 入口即查取消：已取消的任务不应再发任何请求。
        try Task.checkCancellation()
        var primaryError: Error?
        for (index, provider) in ([primary] + fallbacks).enumerated() {
            do {
                let result = try await provider.translate(
                    text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage
                )
                if index > 0 {
                    // 兜底命中说明主端点异常，记录（不含用户文本）。
                    AppLogger.translation.notice(
                        "\(provider.name, privacy: .public) fallback used (primary failed)"
                    )
                }
                return result
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if index == 0 { primaryError = error }
                AppLogger.translation.debug(
                    "Provider \(provider.name, privacy: .public) failed, trying next"
                )
            }
        }
        throw primaryError ?? TranslationError.network
    }
}
