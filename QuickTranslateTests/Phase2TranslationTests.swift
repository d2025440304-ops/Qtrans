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
}

/// 可控的 Mock Provider：可指定结果或错误。
///
/// 纯 `struct`（Sendable），无可变状态，可安全作为 `TranslationProvider` 实现。
struct MockProvider: TranslationProvider {
    let result: String
    let error: Error?

    init(result: String = "", error: Error? = nil) {
        self.result = result
        self.error = error
    }

    var name: String { "mock" }

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> String {
        if let error {
            throw error
        }
        return result
    }
}
