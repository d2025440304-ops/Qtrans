import Foundation
import Testing
@testable import QuickTranslate

/// 单词模式测试（PRODUCT.md 场景 C）：词典解析、单词判定、ViewModel 渐进增强。
struct WordDictionaryTests {
    // MARK: - isWordLike

    @Test("单词判定：单词为真，词组/空串/超长为假")
    func wordLikeDetection() {
        #expect(DictionaryService.isWordLike("concurrency"))
        #expect(DictionaryService.isWordLike("  don't  "))
        #expect(DictionaryService.isWordLike("C++"))
        #expect(DictionaryService.isWordLike("虚拟内存"))

        #expect(!DictionaryService.isWordLike("memory management"))
        #expect(!DictionaryService.isWordLike(""))
        #expect(!DictionaryService.isWordLike("   "))
        #expect(!DictionaryService.isWordLike("12345"))
        #expect(!DictionaryService.isWordLike(String(repeating: "a", count: 33)))
    }

    // MARK: - URL 构造

    @Test("词典 URL：同时携带 dt=t/bd/rm 三个参数")
    func makeURLIncludesDictionaryParams() throws {
        let url = try #require(DictionaryService.makeURL(word: "concurrency", sourceLanguage: "en", targetLanguage: "zh-CN"))
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.query)
        #expect(query.contains("dt=bd"))
        #expect(query.contains("dt=rm"))
        #expect(query.contains("dt=t"))
        #expect(query.contains("sl=en"))
        #expect(query.contains("tl=zh-CN"))
    }

    // MARK: - 响应解析（fixture 取自 2026-09 真实端点响应）

    @Test("解析词典板：多词性释义分组 + 词性中文化")
    func parsesDictionaryBoard() throws {
        // "run" 的真实响应（截断反向索引）：词典板位于 root[1]。
        let json = """
        [[["跑步","run",null,null,10],[null,null,"Pǎobù","rən"]],[["verb",["运行","执行","跑","经营","奔跑"],[["运行",["run","move"],null,0.6]],"run",10],["noun",["跑步","奔跑"],[["跑步",["run"],null,0.1]],"run",5]],"en"]
        """
        let entry = try #require(try DictionaryService.parse(data: Data(json.utf8)))

        #expect(entry.senses.count == 2)
        #expect(entry.senses[0].partOfSpeech == "动词")
        #expect(entry.senses[0].meanings == ["运行", "执行", "跑", "经营", "奔跑"])
        #expect(entry.senses[1].partOfSpeech == "名词")
        #expect(entry.phonetic == "rən")
    }

    @Test("解析源词音标：句段数组末尾的罗马音段")
    func parsesPhoneticFromRomanizationSegment() throws {
        // "hello" 的真实响应（截断）：[null,null,"译文罗马音","源词IPA"]。
        let json = """
        [[["你好","hello",null,null,10],[null,null,"Nǐ hǎo","həˈlō"]],[["interjection",["你好!","喂!"],[["你好!",["Hello!","Hi!"],null,0.13]],"Hello!",9]],"en"]
        """
        let entry = try #require(try DictionaryService.parse(data: Data(json.utf8)))
        // 卡片展示源词（用户查询词）发音，取 seg[3] 而非译文的 "Nǐ hǎo"。
        #expect(entry.phonetic == "həˈlō")
    }

    @Test("无词典板但带罗马音段：返回纯音标条目（如专有名词/生僻词）")
    func phoneticOnlyWithoutDictionaryBoard() throws {
        // "concurrency" 的真实响应：无词典板，但句段数组带罗马音段。
        let json = """
        [[["并发性","concurrency",null,null,3,null,null,[[]],[[["6ffafab0","en_zh.md"]]]],[null,null,"Bìngfā xìng","kənˈkərənsē"]],null,"en",null,null,null,0.96,[],[["en"],null,[0.96],["en"]]]
        """
        let entry = try #require(try DictionaryService.parse(data: Data(json.utf8)))
        #expect(entry.senses.isEmpty)
        #expect(entry.phonetic == "kənˈkərənsē")
        #expect(!entry.isEmpty)
    }

    @Test("纯句段响应（词组，无词典板无罗马音）返回 nil")
    func returnsNilWithoutDictionaryBoard() throws {
        let json = """
        [[["内存管理","memory management"]],null,"en"]
        """
        let entry = try DictionaryService.parse(data: Data(json.utf8))
        #expect(entry == nil)
    }

    @Test("非法 JSON 抛 invalidResponse")
    func throwsOnMalformedJSON() {
        #expect(throws: TranslationError.invalidResponse) {
            try DictionaryService.parse(data: Data("not json".utf8))
        }
    }

    // MARK: - ViewModel 渐进增强

    @Test("单词输入：译文上屏后词典卡片异步补齐")
    @MainActor
    func enrichmentFillsDictionaryForWords() async throws {
        let entry = DictionaryEntry(
            phonetic: nil,
            senses: [.init(partOfSpeech: "名词", meanings: ["并发"])]
        )
        let service = TranslationService(provider: MockProvider(result: "并发"))
        let dictionary = DictionaryService { _, _, _ in entry }
        let vm = TranslationViewModel(service: service, dictionaryService: dictionary, debounce: .milliseconds(5))

        vm.inputText = "concurrency"
        try await Task.sleep(for: .milliseconds(150))

        #expect(vm.resultText == "并发")
        #expect(vm.dictionary == entry)
        vm.cancel()
    }

    @Test("词组输入：不触发词典增强")
    @MainActor
    func enrichmentSkipsPhrases() async throws {
        let service = TranslationService(provider: MockProvider(result: "内存管理"))
        let dictionary = DictionaryService { _, _, _ in
            DictionaryEntry(phonetic: nil, senses: [.init(partOfSpeech: "名词", meanings: ["不应出现"])])
        }
        let vm = TranslationViewModel(service: service, dictionaryService: dictionary, debounce: .milliseconds(5))

        vm.inputText = "memory management"
        try await Task.sleep(for: .milliseconds(150))

        #expect(vm.resultText == "内存管理")
        #expect(vm.dictionary == nil)
        vm.cancel()
    }

    @Test("新输入取消进行中的词典增强：过期结果不上屏")
    @MainActor
    func newInputCancelsPendingEnrichment() async throws {
        let entry = DictionaryEntry(
            phonetic: nil,
            senses: [.init(partOfSpeech: "名词", meanings: ["过期词条"])]
        )
        let service = TranslationService(provider: MockProvider(result: "译文"))
        let dictionary = DictionaryService { _, _, _ in
            try await Task.sleep(for: .milliseconds(120))
            return entry
        }
        let vm = TranslationViewModel(service: service, dictionaryService: dictionary, debounce: .milliseconds(5))

        vm.inputText = "stale"
        try await Task.sleep(for: .milliseconds(30))
        // 新输入（词组，不触发新的增强）应使第一个增强任务作废。
        vm.inputText = "a whole sentence here"
        try await Task.sleep(for: .milliseconds(200))

        #expect(vm.dictionary == nil)
        vm.cancel()
    }

    @Test("词典查询失败静默降级：译文正常展示，卡片为 nil")
    @MainActor
    func lookupFailureDegradesSilently() async throws {
        let service = TranslationService(provider: MockProvider(result: "并发"))
        let dictionary = DictionaryService { _, _, _ in throw TranslationError.network }
        let vm = TranslationViewModel(service: service, dictionaryService: dictionary, debounce: .milliseconds(5))

        vm.inputText = "concurrency"
        try await Task.sleep(for: .milliseconds(150))

        #expect(vm.resultText == "并发")
        #expect(vm.dictionary == nil)
        #expect(vm.errorMessage == nil)
        vm.cancel()
    }
}
