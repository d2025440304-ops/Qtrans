import Foundation
import NaturalLanguage

/// MyMemory 翻译提供者（大陆网络兜底）。
///
/// 使用免 key 端点 `api.mymemory.translated.net/get`（免费额度 5000 词/天），
/// 该主机在国内可达，作为 `FallbackProvider` 链上 Google 端点失效时的兜底
/// （Google gtx/mobile 端点在大陆网络不可达）。
///
/// 限制：`langpair` 不支持 `auto`，且单次查询上限 500 字符；本类内部做
/// 本地语言兜底检测与 500 字符以内分块翻译，外部调用方无感。
struct MyMemoryProvider: TranslationProvider {
    var name: String { "mymemory" }

    private static let timeout: TimeInterval = 4
    private static let maxAttempts = 2
    /// 单次查询上限（MyMemory 文档为 500 字符；留余量避免边界被拒）。
    private static let chunkLength = 480

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        let source = Self.resolveSource(sourceLanguage, text: text)
        let chunks = Self.chunks(of: text)
        var pieces: [String] = []
        pieces.reserveCapacity(chunks.count)
        for (index, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            if index > 0 {
                // 分块之间稍作间隔，避免连续请求触发限流。
                try await Task.sleep(nanoseconds: 120_000_000)
            }
            pieces.append(try await Self.performWithRetry(
                text: chunk, source: source, targetLanguage: targetLanguage
            ))
        }
        return ProviderOutput(text: pieces.joined(), provider: name)
    }

    private static func performWithRetry(
        text: String, source: String, targetLanguage: String
    ) async throws -> String {
        var lastError = TranslationError.network
        for attempt in 0..<Self.maxAttempts {
            try Task.checkCancellation()
            if attempt > 0 {
                try await Task.sleep(nanoseconds: 200_000_000)
            }
            do {
                return try await Self.perform(text: text, source: source, targetLanguage: targetLanguage)
            } catch let error as TranslationError {
                guard error == .network else { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    /// 单块查询：发起请求并解析。
    private static func perform(text: String, source: String, targetLanguage: String) async throws -> String {
        guard let url = makeURL(text: text, source: source, targetLanguage: targetLanguage) else {
            throw TranslationError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("QuickTranslate/1.0", forHTTPHeaderField: "User-Agent")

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

    /// 构造请求 URL。`langpair` 形如 `en|zh-CN`，竖线必须百分号编码为 `%7C`。
    /// 与 gtx 一致复用 `GoogleTranslateProvider.percentEncoded`（`+`/`&` 等同样编码）。
    static func makeURL(text: String, source: String, targetLanguage: String) -> URL? {
        guard var components = URLComponents(string: "https://api.mymemory.translated.net/get") else {
            return nil
        }
        let items: [(name: String, value: String)] = [
            ("q", text),
            ("langpair", "\(source)|\(targetLanguage)"),
        ]
        components.percentEncodedQueryItems = items.map { item in
            URLQueryItem(name: item.name, value: GoogleTranslateProvider.percentEncoded(item.value))
        }
        return components.url
    }

    /// 解析 MyMemory 响应，返回译文；语义错误（配额耗尽/超长/非法语对）抛 invalidResponse，
    /// 避免把错误文案当作译文返回给用户。
    static func parse(data: Data) throws -> String {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw TranslationError.invalidResponse
        }
        guard let root = object as? [String: Any],
              let responseData = root["responseData"] as? [String: Any],
              let translated = responseData["translatedText"] as? String else {
            throw TranslationError.invalidResponse
        }
        // 配额耗尽时 HTTP 仍为 200，translatedText 是英文警告文本；
        // 译文与 responseDetails 两处都要检测，避免把警告当译文展示。
        let details = root["responseDetails"] as? String ?? ""
        guard Self.isSuccessful(root),
              !Self.isErrorText(translated),
              !Self.isErrorText(details) else {
            throw TranslationError.invalidResponse
        }
        guard !translated.isEmpty else { throw TranslationError.emptyResult }
        return translated
    }

    /// MyMemory 无 `auto` 语对；源语言缺失时按文本本地兜底检测，
    /// 与 `TranslationService` 的非 CJK 启发式保持一致。
    static func resolveSource(_ source: String?, text: String) -> String {
        if let source, !source.isEmpty { return source }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage else { return "en" }
        switch language {
        case .simplifiedChinese: return "zh-CN"
        case .traditionalChinese: return "zh-TW"
        case .japanese: return "ja"
        case .korean: return "ko"
        default: return "en"
        }
    }

    /// 超长文本分块：优先在句末标点断开，其次空白，最后硬切，每块 ≤ 上限。
    static func chunks(of text: String, maxLength: Int = chunkLength) -> [String] {
        guard text.count > maxLength else { return [text] }

        var result: [String] = []
        var start = text.startIndex
        while start < text.endIndex {
            let end = text.index(start, offsetBy: maxLength, limitedBy: text.endIndex) ?? text.endIndex
            var cut = end
            var cursor = text.index(before: end)
            while cursor > start {
                let char = text[cursor]
                if Self.isSentenceBoundary(char) {
                    cut = text.index(after: cursor)
                    break
                }
                if char.isWhitespace, cut == end {
                    cut = text.index(after: cursor)
                    break
                }
                cursor = text.index(before: cursor)
            }
            result.append(String(text[start..<cut]))
            start = cut
        }
        return result
    }

    private static func isSentenceBoundary(_ char: Character) -> Bool {
        char == "。" || char == "，" || char == "！" || char == "？" ||
        char == "." || char == "," || char == "!" || char == "?" ||
        char == ";" || char == "；" || char == "\n"
    }

    private static func isSuccessful(_ root: [String: Any]) -> Bool {
        if let quotaFinished = root["quotaFinished"] as? Bool, quotaFinished { return false }
        // responseStatus 既可能是数字也可能是字符串（如 "403"）。
        if let status = root["responseStatus"] as? Int { return status == 200 }
        if let status = root["responseStatus"] as? String { return status == "200" }
        return true
    }

    private static func isErrorText(_ translated: String) -> Bool {
        let upper = translated.uppercased()
        // 含配额耗尽警告（实测：quotaFinished 为 null、responseStatus 缺失，
        // 只能靠文本特征识别）与各类语义错误标记。
        return ["INVALID LANGUAGE", "QUERY LENGTH", "NO QUERY", "PLEASE SELECT", "LIMIT EXCEEDED",
                "MYMEMORY WARNING", "ALL AVAILABLE FREE TRANSLATIONS"]
            .contains(where: upper.contains)
    }
}
