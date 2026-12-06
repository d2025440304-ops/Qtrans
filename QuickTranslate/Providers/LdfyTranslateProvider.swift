import Foundation

/// LDFY 翻译 Provider：使用用户 Key（Keychain）访问专用翻译接口。
struct LdfyTranslateProvider: TranslationProvider {
    var name: String { "ldfy" }

    private static let endpoint = URL(string: "https://ldfy.cc/translation/language/translate")
    private static let timeout: TimeInterval = 4
    private static let maxAttempts = 2

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        guard let url = Self.endpoint else { throw TranslationError.invalidResponse }
        guard let apiKey = try KeychainStore.load(.ldfyAPIKey), !apiKey.isEmpty else {
            throw TranslationError.network
        }

        let body = RequestBody(
            text: text,
            sourceLang: Self.normalizeLanguage(sourceLanguage ?? "auto"),
            targetLang: Self.normalizeLanguage(targetLanguage),
            type: "2"
        )
        let payload: Data
        do {
            payload = try JSONEncoder().encode(body)
        } catch {
            throw TranslationError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = payload

        var lastError = TranslationError.network
        for attempt in 0..<Self.maxAttempts {
            try Task.checkCancellation()
            if attempt > 0 {
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            do {
                return ProviderOutput(text: try await Self.perform(request: request), provider: name)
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
        return try parse(data: data)
    }

    static func parse(data: Data) throws -> String {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw TranslationError.invalidResponse
        }
        guard let root = object as? [String: Any] else {
            throw TranslationError.invalidResponse
        }
        let code: Int?
        if let intCode = root["code"] as? Int {
            code = intCode
        } else if let stringCode = root["code"] as? String {
            code = Int(stringCode)
        } else {
            code = nil
        }
        guard code == 200 else { throw TranslationError.network }
        guard let dataObj = root["data"] as? [String: Any],
              let translated = dataObj["translatedText"] as? String,
              !translated.isEmpty else {
            throw TranslationError.emptyResult
        }
        return translated
    }

    private static func normalizeLanguage(_ code: String) -> String {
        if code == "zh-CN" || code == "zh-TW" { return "zh" }
        return code
    }

    private struct RequestBody: Encodable {
        let text: String
        let sourceLang: String
        let targetLang: String
        let type: String
    }
}
