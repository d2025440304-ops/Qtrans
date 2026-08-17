import Foundation

/// Google 翻译提供者（ADR-011）。
///
/// 使用非官方免费端点 `translate.googleapis.com/translate_a/single?client=gtx`
/// （无需 API Key），请求由 `URLSession` 发起（async/await，PERFORMANCE.md §6）。
///
/// 注意：该端点未文档化，解析逻辑全部隔离在此类内部，便于将来
/// 切换官方 Cloud Translation API / 其他 Provider（协议抽象）。
struct GoogleTranslateProvider: TranslationProvider {
    var name: String { "google" }

    /// 请求超时（秒）。
    private static let timeout: TimeInterval = 10

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> String {
        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            throw TranslationError.invalidResponse
        }
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: sourceLanguage ?? "auto"),
            URLQueryItem(name: "tl", value: targetLanguage),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text),
        ]
        guard let url = components.url else {
            throw TranslationError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = Self.timeout

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TranslationError.network
        }

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw TranslationError.network
        }

        let (translated, _) = try Self.parse(data: data)
        guard !translated.isEmpty else {
            throw TranslationError.emptyResult
        }
        return translated
    }

    /// 解析 gtx 端点响应。
    ///
    /// 响应结构（嵌套 JSON）：
    /// ```
    /// [[["translated","original",...],["translated2","original2",...],...], null, "detectedLang", ...]
    /// ```
    /// - 第 0 层数组：句段列表
    /// - 每段数组第 0 个元素：译文
    /// - 第 2 个元素：检测到的源语言
    ///
    /// 返回 (译文, 检测到的源语言 ISO 代码?)。
    /// 设计为 `static` 以便单元测试直接验证解析逻辑（不依赖网络）。
    static func parse(data: Data) throws -> (translated: String, detectedLanguage: String?) {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw TranslationError.invalidResponse
        }
        guard let root = object as? [Any],
              let segments = root.first as? [Any] else {
            throw TranslationError.invalidResponse
        }

        var pieces: [String] = []
        for segment in segments {
            if let array = segment as? [Any], let first = array.first as? String {
                pieces.append(first)
            }
        }

        var detected: String? = nil
        if root.count > 2, let lang = root[2] as? String, !lang.isEmpty {
            detected = lang
        }

        return (pieces.joined(), detected)
    }
}
