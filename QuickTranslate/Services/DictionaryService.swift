import Foundation

/// 单词词典服务（PRODUCT.md 场景 C）。
///
/// 数据源：与 `GoogleTranslateProvider` 相同的 gtx 端点，追加 `dt=bd`
/// （词典板：词性+释义）与 `dt=rm`（罗马音）参数——同一请求带回词典数据，
/// 无需额外数据源或 Key（ADR-011 延伸）。
///
/// 定位是**渐进增强**：主翻译由竞速链上屏（速度优先），单词查询随后
/// 异步补充词典卡片；任何失败静默返回 nil，绝不影响主翻译流程。
struct DictionaryService: Sendable {
    /// 单次请求超时。词典是增强信息，超时即放弃，不重试。
    private static let timeout: TimeInterval = 3

    /// 词典查询闭包。struct 持闭包便于测试注入（AGENTS.md：Explicit、Testable）。
    var lookup: @Sendable (_ word: String, _ sourceLanguage: String?, _ targetLanguage: String) async throws -> DictionaryEntry?

    /// 默认实现：gtx 端点。
    init() {
        self.lookup = Self.liveLookup
    }

    /// 测试/预览注入。
    init(lookup: @escaping @Sendable (_ word: String, _ sourceLanguage: String?, _ targetLanguage: String) async throws -> DictionaryEntry?) {
        self.lookup = lookup
    }

    /// 单词判定：PRODUCT.md 场景 C 仅针对单词，词组与长句走普通翻译。
    /// 无空白、长度 1~32、至少含一个字母；连字符/撇号/点/`+`（C++）视为单词成分。
    static func isWordLike(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32 else { return false }
        guard !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }) else { return false }
        return trimmed.contains(where: \.isLetter)
    }

    // MARK: - Live implementation

    private static let liveLookup: @Sendable (String, String?, String) async throws -> DictionaryEntry? = { word, source, target in
        guard let url = makeURL(word: word, sourceLanguage: source, targetLanguage: target) else {
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue(GoogleTranslateProvider.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            return nil
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return nil
        }
        return try? parse(data: data)
    }

    /// 构造词典查询 URL。`static` 便于单测（不依赖网络）。
    static func makeURL(word: String, sourceLanguage: String?, targetLanguage: String) -> URL? {
        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            return nil
        }
        let items: [(name: String, value: String)] = [
            ("client", "gtx"),
            ("sl", sourceLanguage ?? "auto"),
            ("tl", targetLanguage),
            ("dt", "t"),
            ("dt", "bd"),
            ("dt", "rm"),
            ("q", word),
        ]
        components.percentEncodedQueryItems = items.map { item in
            URLQueryItem(name: item.name, value: GoogleTranslateProvider.percentEncoded(item.value))
        }
        return components.url
    }

    /// 解析 gtx 词典响应。端点未文档化，按结构特征识别词典板元素，
    /// 解析失败抛 `invalidResponse`（liveLookup 捕获后静默降级为 nil）。
    ///
    /// 实测响应结构（`dt=bd` + `dt=rm`，2026-09 真实端点验证）：
    /// ```
    /// [ 句段数组, 词典板, "detectedLang", ... ]
    /// ```
    /// - 句段数组（root[0]）末尾的罗马音段 `[null, null, "译文的罗马音", "源词音标"]`
    ///   ——源词音标即场景 C 的「音标」（英文 IPA / 中文拼音）
    /// - 词典板（root[1]，可能缺席）为 `[["verb", ["运行","执行",…], […反向索引…], …], …]`
    static func parse(data: Data) throws -> DictionaryEntry? {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw TranslationError.invalidResponse
        }
        guard let root = object as? [Any] else {
            throw TranslationError.invalidResponse
        }

        var senses: [DictionaryEntry.Sense] = []
        var phonetic: String?

        // 源词音标：句段数组内形如 [NSNull, NSNull, String, String] 的罗马音段。
        // JSONSerialization 将 JSON null 反序列化为 NSNull（而非 nil）。
        if let segments = root.first as? [Any] {
            for segment in segments {
                guard let seg = segment as? [Any], seg.count >= 3,
                      seg[0] is NSNull, seg[1] is NSNull else { continue }
                // seg[2] = 译文罗马音，seg[3] = 源词音标；卡片展示的是
                // 用户查询的源词发音，优先取 seg[3]。
                let source = seg.count >= 4 ? (seg[3] as? String) : nil
                let target = seg[2] as? String
                phonetic = [source, target].compactMap { $0 }.first(where: { !$0.isEmpty }) ?? phonetic
            }
        }

        // 词典板：root 元素中的「数组的数组」，内部数组以 String(词性) + [String](释义)
        // 开头。句段数组虽同为 [[Any]]，但其首元素为 [译文, 原文, …]（第 2 位是
        // String），不满足词性形状，天然被排除。
        for element in root.dropFirst() {
            if let board = element as? [[Any]], let first = board.first,
               first.count >= 2, first[0] is String, first[1] is [Any] {
                senses += parseSenses(board)
            }
        }

        guard !senses.isEmpty || phonetic != nil else { return nil }
        return DictionaryEntry(phonetic: phonetic, senses: senses)
    }

    private static func parseSenses(_ board: [[Any]]) -> [DictionaryEntry.Sense] {
        board.compactMap { group in
            guard let pos = group.first as? String,
                  group.count >= 2,
                  let rawMeanings = group[1] as? [Any] else { return nil }
            let meanings = rawMeanings.compactMap { $0 as? String }.filter { !$0.isEmpty }
            guard !meanings.isEmpty else { return nil }
            return DictionaryEntry.Sense(partOfSpeech: localized(pos), meanings: meanings)
        }
    }

    /// gtx 词性英文标签 -> 中文；未收录标签保留原文（端点未文档化，防御式）。
    private static func localized(_ partOfSpeech: String) -> String {
        switch partOfSpeech {
        case "noun": return "名词"
        case "verb": return "动词"
        case "adjective": return "形容词"
        case "adverb": return "副词"
        case "preposition": return "介词"
        case "pronoun": return "代词"
        case "conjunction": return "连词"
        case "interjection", "exclamation": return "感叹词"
        case "numeral": return "数词"
        case "article": return "冠词"
        case "phrase": return "短语"
        case "prefix": return "前缀"
        case "suffix": return "后缀"
        default: return partOfSpeech
        }
    }
}
