import Foundation

/// Google 翻译提供者（ADR-011）。
///
/// 使用非官方免费端点 `translate.googleapis.com/translate_a/single?client=gtx`
/// （无需 API Key），请求由 `URLSession` 发起（async/await，PERFORMANCE.md §6）。
///
/// 注意：该端点未文档化，解析逻辑全部隔离在此类内部，便于将来
/// 切换官方 Cloud Translation API / 其他 Provider（协议抽象）。
///
/// 该端点在部分网络环境下间歇性不可达；正常响应 < 1s，
/// 因此使用较短超时 + 快速重试（PERFORMANCE.md §6），
/// 避免单次请求挂满 10s 才报错。
struct GoogleTranslateProvider: TranslationProvider {
    var name: String { "google" }

    /// 单次请求超时（秒）。正常响应 < 1s，4s 足够覆盖慢网络。
    private static let timeout: TimeInterval = 4
    /// 最大尝试次数（首次 + 重试）。端点偶发连接失败，重试常可恢复。
    private static let maxAttempts = 2

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        // 单词模式一次请求同时取回译文与词典，避免额外的词典请求。
        // 设置关闭词典卡片时不再请求 bd/rm，节省流量。
        let includeDictionary = AppSettings().showDictionary && DictionaryService.isWordLike(text)
        guard let url = Self.makeURL(
            text: text,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            includeDictionary: includeDictionary
        ) else {
            throw TranslationError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = Self.timeout
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        var lastError = TranslationError.network
        for attempt in 0..<Self.maxAttempts {
            try Task.checkCancellation()
            if attempt > 0 {
                // 重试前确认任务未被取消，避免为已作废的输入发起多余请求。
                guard !Task.isCancelled else { throw CancellationError() }
                // 指数退避：200ms -> 800ms，降低被限流概率（PERFORMANCE.md §6）。
                let backoff = UInt64(200_000_000 * pow(4, Double(attempt - 1)))
                try await Task.sleep(nanoseconds: backoff)
            }
            do {
                let (translated, rawDictionary) = try await Self.perform(
                    request: request,
                    includeDictionary: includeDictionary
                )
                let dictionary = includeDictionary
                    ? DictionaryService.enrichWithSystemDictionary(word: text, entry: rawDictionary)
                    : rawDictionary
                return ProviderOutput(text: translated, provider: name, dictionary: dictionary)
            } catch let error as TranslationError {
                // 仅网络类错误可重试；解析/空结果错误重试无意义。
                guard error == .network else { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    /// 发起单次请求并解析响应。取消信号透传为 `CancellationError`，
    /// 不被映射为网络错误（否则重试逻辑会对已取消请求继续发请求）。
    private static func perform(
        request: URLRequest,
        includeDictionary: Bool
    ) async throws -> (String, DictionaryEntry?) {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw TranslationError.network
        }
        guard !Task.isCancelled else { throw CancellationError() }

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw TranslationError.network
        }

        return try Self.parseOutput(data: data, includeDictionary: includeDictionary)
    }

    /// 同一次响应解析译文与词典（单词模式）。设计为 `static` 便于单测。
    /// 词典是渐进增强：解析失败不影响译文上屏。
    static func parseOutput(
        data: Data,
        includeDictionary: Bool
    ) throws -> (text: String, dictionary: DictionaryEntry?) {
        let (translated, _) = try parse(data: data)
        guard !translated.isEmpty else {
            throw TranslationError.emptyResult
        }
        let dictionary = includeDictionary ? (try? DictionaryService.parse(data: data)) : nil
        return (translated, dictionary)
    }

    /// 构造请求 URL。设计为 `static` 便于单元测试（不依赖网络）。
    ///
    /// 使用 `percentEncodedQueryItems` 手动编码：`URLComponents.queryItems`
    /// 不会编码 `+`，而 query string 中 `+` 会被服务端解释为空格，
    /// 导致 "C++" 类文本丢失（PRODUCT.md 场景 D）。
    static func makeURL(
        text: String,
        sourceLanguage: String?,
        targetLanguage: String,
        includeDictionary: Bool = false
    ) -> URL? {
        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            return nil
        }
        var items: [(name: String, value: String)] = [
            ("client", "gtx"),
            ("sl", sourceLanguage ?? "auto"),
            ("tl", targetLanguage),
            ("dt", "t"),
        ]
        if includeDictionary {
            items.append(("dt", "bd"))
            items.append(("dt", "rm"))
        }
        items.append(("q", text))
        components.percentEncodedQueryItems = items.map { item in
            URLQueryItem(name: item.name, value: percentEncoded(item.value))
        }
        return components.url
    }

    /// query value 百分号编码：在 `urlQueryAllowed` 基础上排除
    /// query 语法保留字符（`+`、`&`、`=`、`?`、`/`），避免歧义。
    /// internal：备用端点 Provider 复用同一编码规则。
    static func percentEncoded(_ value: String) -> String? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=?/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    /// 浏览器 UA：部分网络环境/CDN 对无 UA 请求直接拒绝。
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"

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
