import Foundation

/// Google 翻译移动端点 Provider（备用）。
///
/// 与 `GoogleTranslateProvider`（gtx 桌面端点）协议相同但主机与参数不同：
/// `translate.googleapis.com/translate_a/single?client=gtx` 之外，
/// Google 还维护多个等价镜像路径（如 `dt=t` 变体与 mobile client 参数）。
/// 当主端点被限流/改协议时，备用路径常仍可用，作为 FallbackProvider 的第二跳。
///
/// 解析逻辑与主端点完全一致，复用 `GoogleTranslateProvider.parse`。
struct GoogleMobileTranslateProvider: TranslationProvider {
    var name: String { "google-mobile" }

    private static let timeout: TimeInterval = 4
    private static let maxAttempts = 2

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> String {
        guard let url = Self.makeURL(text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage) else {
            throw TranslationError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = Self.timeout
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        var lastError = TranslationError.network
        for attempt in 0..<Self.maxAttempts {
            try Task.checkCancellation()
            if attempt > 0 {
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            do {
                return try await Self.perform(request: request)
            } catch let error as TranslationError {
                guard error == .network else { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    private static func perform(request: URLRequest) async throws -> String {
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
        let (translated, _) = try GoogleTranslateProvider.parse(data: data)
        guard !translated.isEmpty else { throw TranslationError.emptyResult }
        return translated
    }

    /// mobile client 参数（`client=mobile-gtx`）：与桌面端点返回同构数据。
    static func makeURL(text: String, sourceLanguage: String?, targetLanguage: String) -> URL? {
        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            return nil
        }
        let items: [(name: String, value: String)] = [
            ("client", "mobile-gtx"),
            ("sl", sourceLanguage ?? "auto"),
            ("tl", targetLanguage),
            ("dt", "t"),
            ("q", text),
        ]
        components.percentEncodedQueryItems = items.map { item in
            URLQueryItem(name: item.name, value: GoogleTranslateProvider.percentEncoded(item.value))
        }
        return components.url
    }

    /// 浏览器 UA：部分网络环境下无 UA 请求会被拒。
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
}
