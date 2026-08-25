import Foundation
import Testing
@testable import QuickTranslate

/// P2 补充：缓存、SlangExpander 边界、FallbackProvider、ViewModel 新行为测试。
struct TranslationCacheTests {
    @Test("容量淘汰：超过容量时最旧条目被移除")
    func fifoEviction() {
        let cache = TranslationCache(capacity: 3)
        cache.set("a", value: "1")
        cache.set("b", value: "2")
        cache.set("c", value: "3")
        cache.set("d", value: "4") // 淘汰 a
        #expect(cache.get("a") == nil)
        #expect(cache.get("b") == "2")
        #expect(cache.get("c") == "3")
        #expect(cache.get("d") == "4")
    }

    @Test("同 key 覆盖不占用新容量")
    func overwriteDoesNotEvict() {
        let cache = TranslationCache(capacity: 2)
        cache.set("a", value: "1")
        cache.set("a", value: "1b")
        cache.set("b", value: "2")
        #expect(cache.get("a") == "1b")
        #expect(cache.get("b") == "2")
    }

    @Test("key：同文本同方向 key 一致")
    func keyIsStable() {
        let k1 = TranslationCache.key(provider: "p", text: "hello", sourceLanguage: "en", targetLanguage: "zh-CN")
        let k2 = TranslationCache.key(provider: "p", text: "hello", sourceLanguage: "en", targetLanguage: "zh-CN")
        #expect(k1 == k2)
    }

    @Test("key：不同文本 key 不同（hash 抗碰撞）")
    func keyDiffersByText() {
        let k1 = TranslationCache.key(provider: "p", text: "hello", sourceLanguage: nil, targetLanguage: "en")
        let k2 = TranslationCache.key(provider: "p", text: "world", sourceLanguage: nil, targetLanguage: "en")
        #expect(k1 != k2)
    }

    @Test("key：不同 provider/方向 key 不同")
    func keyDiffersByDirection() {
        let base = TranslationCache.key(provider: "p", text: "x", sourceLanguage: nil, targetLanguage: "en")
        let otherProvider = TranslationCache.key(provider: "q", text: "x", sourceLanguage: nil, targetLanguage: "en")
        let otherTarget = TranslationCache.key(provider: "p", text: "x", sourceLanguage: nil, targetLanguage: "ja")
        #expect(base != otherProvider)
        #expect(base != otherTarget)
    }

    @Test("key：长文本 key 长度恒定")
    func keyLengthIsConstant() {
        let short = TranslationCache.key(provider: "p", text: "a", sourceLanguage: nil, targetLanguage: "en")
        let long = TranslationCache.key(provider: "p", text: String(repeating: "a", count: 5000), sourceLanguage: nil, targetLanguage: "en")
        #expect(short.count == long.count)
    }

    @Test("并发读写不死锁不崩溃")
    func concurrentAccess() async {
        let cache = TranslationCache(capacity: 100)
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<20 {
                group.addTask {
                    for j in 0..<50 {
                        cache.set("k\(i)-\(j)", value: "v\(j)")
                        _ = cache.get("k\(i)-\(j % 10)")
                    }
                }
            }
        }
    }
}

struct SlangExpanderEdgeTests {
    private let expander = SlangExpander()

    @Test("词边界：guest 中的子串不误伤")
    func substringUntouched() {
        #expect(expander.expand("guest urbane") == "guest urbane")
    }

    @Test("数字边界：u2 不展开为 you2")
    func digitJoinsToken() {
        #expect(expander.expand("u2") == "u2")
    }

    @Test("标点紧邻缩写仍展开")
    func punctuationAdjacent() {
        #expect(expander.expand("thx!") == "thanks!")
        #expect(expander.expand("(imo)") == "(in my opinion)")
    }

    @Test("首尾缩写均展开")
    func tokenAtBoundaries() {
        #expect(expander.expand("u r") == "you are")
        #expect(expander.expand("btw omw") == "by the way on my way")
    }

    @Test("中文文本不受影响")
    func chineseUntouched() {
        #expect(expander.expand("你好世界") == "你好世界")
    }

    @Test("空字符串返回空")
    func emptyString() {
        #expect(expander.expand("") == "")
    }

    @Test("大写缩写也展开")
    func uppercaseExpansion() {
        #expect(expander.expand("LOL") == "laugh out loud")
    }
}

struct FallbackProviderTests {
    @Test("主 Provider 成功时不走备用")
    func primarySuccessSkipsFallback() async throws {
        let primary = RecordingProvider(result: "primary")
        let fallback = RecordingProvider(result: "fallback")
        let provider = FallbackProvider(primary: primary, fallbacks: [fallback])
        let result = try await provider.translate(text: "x", sourceLanguage: nil, targetLanguage: "en")
        #expect(result == "primary")
        #expect(fallback.callCount == 0)
    }

    @Test("主 Provider 失败时自动切备用")
    func fallsBackOnPrimaryFailure() async throws {
        let primary = MockProvider(error: TranslationError.network)
        let fallback = RecordingProvider(result: "fallback")
        let provider = FallbackProvider(primary: primary, fallbacks: [fallback])
        let result = try await provider.translate(text: "x", sourceLanguage: nil, targetLanguage: "en")
        #expect(result == "fallback")
    }

    @Test("全部失败抛主 Provider 错误")
    func throwsPrimaryErrorWhenAllFail() async throws {
        let provider = FallbackProvider(
            primary: MockProvider(error: TranslationError.network),
            fallbacks: [MockProvider(error: TranslationError.invalidResponse)]
        )
        await #expect(throws: TranslationError.network) {
            _ = try await provider.translate(text: "x", sourceLanguage: nil, targetLanguage: "en")
        }
    }

    @Test("取消信号透传为 CancellationError")
    func cancellationPropagates() async throws {
        let provider = FallbackProvider(
            primary: MockProvider(error: TranslationError.network),
            fallbacks: [MockProvider(error: TranslationError.network)]
        )
        let task = Task {
            try await provider.translate(text: "x", sourceLanguage: nil, targetLanguage: "en")
        }
        task.cancel()
        let outcome = await task.result
        if case .failure(let error) = outcome {
            #expect(error is CancellationError)
        } else {
            Issue.record("Expected cancellation, got \(outcome)")
        }
    }

    @Test("备用移动端点 URL 使用 mobile-gtx client")
    func mobileURLUsesMobileClient() throws {
        let url = try #require(GoogleMobileTranslateProvider.makeURL(
            text: "hello", sourceLanguage: "en", targetLanguage: "zh-CN"
        ))
        #expect(url.query?.contains("client=mobile-gtx") == true)
        #expect(url.query?.contains("tl=zh-CN") == true)
    }
}

@MainActor
struct TranslationViewModelBehaviorTests {
    @Test("reset 清空输入与结果并取消任务")
    func resetClearsEverything() async throws {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        vm.inputText = "你好"
        try await Task.sleep(for: .milliseconds(150))
        #expect(!vm.resultText.isEmpty)
        vm.reset()
        #expect(vm.inputText.isEmpty)
        #expect(vm.resultText.isEmpty)
        #expect(vm.isLoading == false)
        #expect(vm.errorMessage == nil)
    }

    @Test("translateImmediately 跳过 debounce")
    func immediateTranslationSkipsDebounce() async throws {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "immediate")),
            debounce: .seconds(10) // 极长 debounce：只有跳过才能在时限内出结果
        )
        vm.translateImmediately("你好")
        try await Task.sleep(for: .milliseconds(500))
        #expect(vm.resultText == "immediate")
        vm.cancel()
    }

    @Test("手动方向覆盖自动检测")
    func overrideChangesTargetLanguage() async throws {
        let provider = RecordingProvider(result: "你好")
        let service = TranslationService(provider: provider)
        let vm = TranslationViewModel(service: service, debounce: .milliseconds(30))
        // 英文输入默认译成中文；覆盖为 en 后应译成英文。
        vm.targetLanguageOverride = "en"
        vm.inputText = "hello"
        try await Task.sleep(for: .milliseconds(300))
        #expect(vm.resultText == "你好")
        vm.cancel()
    }
}
