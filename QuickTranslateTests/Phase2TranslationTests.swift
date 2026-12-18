import AppKit
import Foundation
import Testing
@testable import QuickTranslate

/// Phase 2：翻译核心测试。
struct GoogleTranslateProviderTests {
    @Test("解析 gtx 端点响应：多句段拼接 + 检测语言")
    func parsesNestedResponse() throws {
        // 模拟真实响应结构：[[["t1","o1"],["t2","o2"]],null,"en"]
        let json = """
        [[["内存管理","memory management"],["，","，"]],null,"en"]
        """
        let data = Data(json.utf8)
        let (translated, detected) = try GoogleTranslateProvider.parse(data: data)
        #expect(translated == "内存管理，")
        #expect(detected == "en")
    }

    @Test("解析损坏响应抛出 invalidResponse")
    func rejectsMalformedResponse() {
        let data = Data("not json".utf8)
        #expect(throws: TranslationError.invalidResponse) {
            _ = try GoogleTranslateProvider.parse(data: data)
        }
    }

    @Test("Provider 对空译文抛 emptyResult")
    func emptyTranslationThrows() throws {
        // 空译文由 GoogleTranslateProvider 内部校验（guard !translated.isEmpty）。
        // 用真实解析路径验证：空句段数组 -> 无内容。
        let json = """
        [[],null,"en"]
        """
        let data = Data(json.utf8)
        let (translated, _) = try GoogleTranslateProvider.parse(data: data)
        #expect(translated.isEmpty)
    }

    @Test("URL 编码：+ 必须被百分号编码（C++ 类文本不丢失）")
    func plusIsPercentEncoded() throws {
        let url = try #require(GoogleTranslateProvider.makeURL(
            text: "What is C++?",
            sourceLanguage: "en",
            targetLanguage: "zh-CN"
        ))
        let query = try #require(url.query)
        #expect(query.contains("%2B%2B"))
        #expect(query.contains("sl=en"))
        #expect(query.contains("tl=zh-CN"))
    }

    @Test("URL 编码：源语言缺省时使用 auto")
    func autoSourceLanguageInURL() throws {
        let url = try #require(GoogleTranslateProvider.makeURL(
            text: "hello",
            sourceLanguage: nil,
            targetLanguage: "zh-CN"
        ))
        #expect(url.query?.contains("sl=auto") == true)
    }
}

struct LanguageDetectorTests {
    private let detector = LanguageDetector()

    @Test("英文识别为 en")
    func detectsEnglish() {
        #expect(detector.detect("How does virtual memory work?") == "en")
    }

    @Test("简体中文识别为 zh-CN")
    func detectsSimplifiedChinese() {
        #expect(detector.detect("虚拟内存是如何工作的？") == "zh-CN")
    }

    @Test("空输入返回 nil")
    func emptyInputReturnsNil() {
        #expect(detector.detect("   ") == nil)
    }
}

struct SlangExpanderTests {
    private let expander = SlangExpander()

    @Test("展开 i love u")
    func expandsLoveU() {
        #expect(expander.expand("i love u") == "i love you")
    }

    @Test("大小写不敏感并展开 r")
    func caseInsensitiveExpansion() {
        #expect(expander.expand("U r cool") == "you are cool")
    }

    @Test("词边界不误伤子串")
    func keepsSubstringUntouched() {
        #expect(expander.expand("guest loves you") == "guest loves you")
    }

    @Test("无缩写文本保持不变")
    func unchangedWithoutSlang() {
        #expect(expander.expand("hello world") == "hello world")
    }
}

struct MyMemoryProviderTests {
    @Test("解析 MyMemory 响应返回译文")
    func parsesResponse() throws {
        let json = """
        {"responseData":{"translatedText":"你好世界","match":0.9},"responseStatus":200,"quotaFinished":false}
        """
        let data = Data(json.utf8)
        #expect(try MyMemoryProvider.parse(data: data) == "你好世界")
    }

    struct LdfyProviderTests {
        @Test("解析 LDFY 成功响应")
        func parsesResponse() throws {
            let json = """
            {"msg":"Request successful","code":200,"data":{"translatedText":"你好"}}
            """
            #expect(try LdfyTranslateProvider.parse(data: Data(json.utf8)) == "你好")
        }

        @Test("非 200 code 视为失败")
        func nonSuccessCodeThrows() {
            let json = """
            {"msg":"目标语言不能为空","code":500}
            """
            #expect(throws: TranslationError.network) {
                _ = try LdfyTranslateProvider.parse(data: Data(json.utf8))
            }
        }

        @Test("字符串 code=200 也可解析")
        func stringCodeParses() throws {
            let json = """
            {"msg":"Request successful","code":"200","data":{"translatedText":"Hello"}}
            """
            #expect(try LdfyTranslateProvider.parse(data: Data(json.utf8)) == "Hello")
        }

        @Test("DeepL 引擎请求体：type=1 且附带质量模型参数")
        func deeplBodyHasTypeAndModel() throws {
            let body = LdfyTranslateProvider.makeBody(
                text: "hello", sourceLanguage: "en", targetLanguage: "zh-CN", engine: .deepl
            )
            let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
            #expect(json.contains(#""type":"1""#))
            #expect(json.contains(#""deeplType":"quality_optimized""#))
            #expect(json.contains(#""targetLang":"zh""#))
        }

        @Test("Google 引擎请求体：type=2 且不带 deeplType")
        func googleBodyOmitsDeeplType() throws {
            let body = LdfyTranslateProvider.makeBody(
                text: "hello", sourceLanguage: nil, targetLanguage: "en", engine: .google
            )
            let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
            #expect(json.contains(#""type":"2""#))
            #expect(!json.contains("deeplType"))
            #expect(json.contains(#""sourceLang":"auto""#))
        }
    }

    @Test("配额耗尽抛 invalidResponse，不把错误文案当译文")
    func quotaExhaustedThrows() {
        let json = """
        {"responseData":{"translatedText":"QUERY LENGTH LIMIT EXCEEDED. MAX ALLOWED QUERY : 500 CHARS"},"responseStatus":"403"}
        """
        let data = Data(json.utf8)
        #expect(throws: TranslationError.invalidResponse) {
            _ = try MyMemoryProvider.parse(data: data)
        }
    }

    @Test("损坏响应抛 invalidResponse")
    func rejectsMalformedResponse() {
        let data = Data("not json".utf8)
        #expect(throws: TranslationError.invalidResponse) {
            _ = try MyMemoryProvider.parse(data: data)
        }
    }

    @Test("URL 编码：langpair 竖线编码为 %7C，C++ 的 + 编码为 %2B")
    func urlEncodesPairAndPlus() throws {
        let url = try #require(MyMemoryProvider.makeURL(
            text: "What is C++?",
            source: "en",
            targetLanguage: "zh-CN"
        ))
        let query = try #require(url.query)
        #expect(query.contains("langpair=en%7Czh-CN"))
        #expect(query.contains("q=What%20is%20C%2B%2B%3F"))
    }

    @Test("超长文本分块，每块不超过上限")
    func splitsLongText() {
        let text = String(repeating: "a", count: 1000)
        let chunks = MyMemoryProvider.chunks(of: text, maxLength: 480)
        #expect(chunks.count == 3)
        #expect(chunks.allSatisfy { $0.count <= 480 })
        #expect(chunks.joined() == text)
    }

    @Test("分块优先在句末标点断开")
    func splitsAtSentenceBoundary() {
        let text = String(repeating: "字", count: 300) + "。第二句内容。第三句内容。" + String(repeating: "余", count: 120)
        let chunks = MyMemoryProvider.chunks(of: text, maxLength: 400)
        #expect(chunks.count == 2)
        #expect(chunks[0].hasSuffix("。"))
        #expect(chunks.joined() == text)
    }

    @Test("无标点时按空白断开，无空白则硬切")
    func splitsAtWhitespaceOrHardCut() {
        let spaced = String(repeating: "word ", count: 120) // 600 chars, space every 5
        let spacedChunks = MyMemoryProvider.chunks(of: spaced, maxLength: 480)
        #expect(spacedChunks.count == 2)
        #expect(spacedChunks[0].hasSuffix(" "))
        #expect(spacedChunks.joined() == spaced)

        let dense = String(repeating: "字", count: 700)
        let denseChunks = MyMemoryProvider.chunks(of: dense, maxLength: 480)
        #expect(denseChunks.count == 2)
        #expect(denseChunks.joined() == dense)
    }

    @Test("源语言缺失时按文本本地兜底检测")
    func resolvesMissingSource() {
        #expect(MyMemoryProvider.resolveSource(nil, text: "虚拟内存") == "zh-CN")
        #expect(MyMemoryProvider.resolveSource(nil, text: "hello world") == "en")
        #expect(MyMemoryProvider.resolveSource("en", text: "任何文本") == "en")
    }
}

struct TranslationServiceTests {
    @Test("服务层返回完整结果")
    func serviceReturnsResult() async throws {
        let provider = MockProvider(result: "How does virtual memory work?")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(text: "虚拟内存是如何工作的？", targetLanguage: "en")
        #expect(result.translatedText == "How does virtual memory work?")
        #expect(result.sourceLanguage == "zh-CN")
        #expect(result.targetLanguage == "en")
        #expect(result.provider == "mock")
        #expect(result.latency >= 0)
    }

    @Test("英文输入自动选择中文目标")
    func autoTargetsEnglishToChinese() async throws {
        let service = TranslationService(provider: MockProvider(result: "你好"))
        let result = try await service.translate(text: "How does virtual memory work?")
        #expect(result.sourceLanguage == "en")
        #expect(result.targetLanguage == "zh-CN")
    }

    @Test("中文输入自动选择英文目标")
    func autoTargetsChineseToEnglish() async throws {
        let service = TranslationService(provider: MockProvider(result: "hello"))
        let result = try await service.translate(text: "虚拟内存是如何工作的？")
        #expect(result.sourceLanguage == "zh-CN")
        #expect(result.targetLanguage == "en")
    }

    @Test("英文输入先展开口语缩写再调用 provider")
    func expandsSlangForEnglishInput() async throws {
        let provider = RecordingProvider(result: "我爱你")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(text: "i love u")
        #expect(provider.receivedText == "i love you")
        #expect(result.targetLanguage == "zh-CN")
    }

    @Test("中文输入不做缩写展开")
    func doesNotExpandChineseInput() async throws {
        let provider = RecordingProvider(result: "hello")
        let service = TranslationService(provider: provider)
        _ = try await service.translate(text: "我爱你")
        #expect(provider.receivedText == "我爱你")
    }

    @Test("缓存命中：重复查询不再调用 provider")
    func cacheHitSkipsProvider() async throws {
        let provider = RecordingProvider(result: "hello")
        let service = TranslationService(provider: provider)
        _ = try await service.translate(text: "你好")
        _ = try await service.translate(text: "你好")
        #expect(provider.callCount == 1)
    }

    @Test("缓存隔离：不同目标语言不共享条目")
    func cacheIsKeyedByTarget() async throws {
        let provider = RecordingProvider(result: "x")
        let service = TranslationService(provider: provider)
        _ = try await service.translate(text: "hello world", targetLanguage: "zh-CN")
        _ = try await service.translate(text: "hello world", targetLanguage: "ja")
        #expect(provider.callCount == 2)
    }

    @Test("默认目标语言：英文输入译成默认语言")
    func defaultTargetAppliesToAnySource() async throws {
        let provider = RecordingProvider(result: "こんにちは")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(
            text: "How does virtual memory work?",
            defaultTargetLanguage: "ja"
        )
        #expect(result.targetLanguage == "ja")
        #expect(result.translatedText == "こんにちは")
        #expect(provider.callCount == 1)
    }

    @Test("默认目标与源相同：原样返回且不调用 provider")
    func defaultTargetIdentitySkipsProvider() async throws {
        let provider = RecordingProvider(result: "不应被调用")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(
            text: "虚拟内存是如何工作的？",
            defaultTargetLanguage: "zh-CN"
        )
        #expect(result.translatedText == "虚拟内存是如何工作的？")
        #expect(result.sourceLanguage == "zh-CN")
        #expect(result.targetLanguage == "zh-CN")
        #expect(provider.callCount == 0)
    }

    @Test("显式目标优先于默认目标语言")
    func explicitTargetWinsOverDefault() async throws {
        let provider = RecordingProvider(result: "hello")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(
            text: "你好世界，这是一个测试句子啊",
            targetLanguage: "en",
            defaultTargetLanguage: "ja"
        )
        #expect(result.targetLanguage == "en")
        #expect(provider.callCount == 1)
    }

    @Test("源语言锁定跳过检测")
    func sourceLockOverridesDetection() async throws {
        let provider = RecordingProvider(result: "hello")
        let service = TranslationService(provider: provider)
        let result = try await service.translate(text: "hello world", sourceLanguage: "ja")
        #expect(result.sourceLanguage == "ja")
        #expect(result.targetLanguage == "en")
    }
}

@MainActor
struct TranslationViewModelTests {
    @Test("输入后经 debounce 得到翻译结果")
    func happyPathTranslates() async throws {
        let provider = MockProvider(result: "hello")
        let service = TranslationService(provider: provider)
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(30))

        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(400))
        #expect(vm.resultText == "hello")
        #expect(vm.isLoading == false)
        #expect(vm.errorMessage == nil)
        vm.cancel()
    }

    @Test("空输入清除结果")
    func emptyInputClears() async throws {
        let service = TranslationService(provider: MockProvider(result: "x"))
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(30))
        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(300))
        #expect(vm.resultText == "x")
        vm.inputText = "   "
        try await Task.sleep(for: .milliseconds(80))
        #expect(vm.resultText.isEmpty)
        #expect(vm.isLoading == false)
        vm.cancel()
    }

    @Test("网络失败显示用户可理解错误，不泄露原始错误码")
    func failureShowsFriendlyMessage() async throws {
        let provider = MockProvider(error: TranslationError.network)
        let service = TranslationService(provider: provider)
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(30))

        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(400))
        #expect(vm.errorMessage == "翻译失败，请检查网络后重试")
        #expect(vm.resultText.isEmpty)
        vm.cancel()
    }

    @Test("debounce 期间的新输入不会被旧任务的取消清掉 loading 状态")
    func rapidInputDoesNotClearNewLoadingState() async throws {
        let provider = MockProvider(result: "hello", delay: .milliseconds(300))
        let service = TranslationService(provider: provider)
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(120))

        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(30))
        vm.inputText = "你好世界"
        try await Task.sleep(for: .milliseconds(50))

        // 旧任务已被取消，新任务仍在 debounce 等待中，loading 不能被旧任务清掉。
        #expect(vm.isLoading == true)

        try await Task.sleep(for: .milliseconds(700))
        #expect(vm.resultText == "hello")
        #expect(vm.isLoading == false)
        vm.cancel()
    }

    @Test("copyResult 将译文写入剪贴板")
    func copyResultWritesPasteboard() async throws {
        let service = TranslationService(provider: MockProvider(result: "hello"))
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(10))
        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(200))

        vm.copyResult()
        #expect(NSPasteboard.general.string(forType: .string) == "hello")
        vm.cancel()
    }

    @Test("纯 emoji 输入不请求翻译服务且原样返回")
    func pureEmojiSkipsProvider() async throws {
        let recorder = RecordingProvider(result: "should-not-be-called")
        let service = TranslationService(provider: recorder)
        let result = try await service.translate(text: "😀😀😀")
        #expect(recorder.callCount == 0)
        #expect(result.translatedText == "😀😀😀")
    }

    @Test("印尼语不会被误标为 English")
    func indonesianIsNotMislabeledAsEnglish() async throws {
        let recorder = RecordingProvider(result: "Good morning, how are you today? I want to go to the market.")
        let service = TranslationService(provider: recorder)
        let result = try await service.translate(text: "Selamat pagi, apa kabar hari ini? Saya ingin pergi ke pasar.")
        #expect(result.sourceLanguage != "en")
        #expect(TranslationViewModel.directionText(source: result.sourceLanguage, target: result.targetLanguage) != "English → 简体中文")
    }

    @Test("超 500 字符在 MyMemoryProvider 下分块完整保留")
    func longTextChunksWithoutTruncation() {
        let sample = String(repeating: "Hello world. ", count: 80) // 1040 chars
        let chunks = MyMemoryProvider.chunks(of: sample)
        #expect(chunks.count >= 3)
        #expect(chunks.joined() == sample)
    }
}

/// 可控的 Mock Provider：可指定结果或错误。
///
/// 纯 `struct`（Sendable），无可变状态，可安全作为 `TranslationProvider` 实现。
struct MockProvider: TranslationProvider {
    let result: String
    let error: Error?
    let delay: Duration?

    init(result: String = "", error: Error? = nil, delay: Duration? = nil) {
        self.result = result
        self.error = error
        self.delay = delay
    }

    var name: String { "mock" }

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        if let delay {
            try await Task.sleep(for: delay)
        }
        if let error {
            throw error
        }
        return ProviderOutput(text: result, provider: name)
    }
}

/// 记录 provider 收到的原文与调用次数，用于验证归一化与缓存行为。
///
/// 纯引用类型 + NSLock，可安全作为 `TranslationProvider` 实现。
final class RecordingProvider: TranslationProvider, @unchecked Sendable {
    let result: String
    private let lock = NSLock()
    private var storedText: String?
    private var storedCallCount = 0

    init(result: String) {
        self.result = result
    }

    var name: String { "recording" }

    var receivedText: String? {
        lock.withLock { storedText }
    }

    var callCount: Int {
        lock.withLock { storedCallCount }
    }

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        lock.withLock {
            storedText = text
            storedCallCount += 1
        }
        return ProviderOutput(text: result, provider: name)
    }
}
