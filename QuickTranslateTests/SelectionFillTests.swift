import Foundation
import Testing
@testable import QuickTranslate

/// 选中文字回填策略（PRODUCT.md 场景 B）。
struct SelectionFillTests {
    @Test("回填策略：空输入且未过期才生效")
    func fillPolicy() {
        #expect(TranslationViewModel.shouldFillSelection(input: "", age: 0))
        #expect(TranslationViewModel.shouldFillSelection(input: "  \n", age: 0.5))
        #expect(TranslationViewModel.shouldFillSelection(input: "", age: 1.5))
        #expect(!TranslationViewModel.shouldFillSelection(input: "typed", age: 0))
        #expect(!TranslationViewModel.shouldFillSelection(input: "", age: 1.6))
    }

    @Test("空输入时回填选中文字并触发翻译")
    @MainActor
    func fillsWhenEmpty() async throws {
        let vm = makeViewModel(result: "你好")
        vm.fillSelection("hello", capturedAt: Date())

        #expect(vm.inputText == "hello")
        try await waitUntilTrue { vm.resultText == "你好" }
        vm.cancel()
    }

    @Test("已有输入时丢弃选中文字，不覆盖用户内容")
    @MainActor
    func ignoresWhenUserTyped() {
        let vm = makeViewModel(result: "你好")
        vm.inputText = "typed"
        vm.fillSelection("selected", capturedAt: Date())

        #expect(vm.inputText == "typed")
        vm.cancel()
    }

    @Test("过期选中文字不填充")
    @MainActor
    func ignoresStaleSelection() {
        let vm = makeViewModel(result: "你好")
        vm.fillSelection("old", capturedAt: Date().addingTimeInterval(-2))

        #expect(vm.inputText.isEmpty)
        vm.cancel()
    }

    @MainActor
    private func makeViewModel(result: String) -> TranslationViewModel {
        TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: result)),
            dictionaryService: DictionaryService { _, _, _ in nil },
            debounce: .milliseconds(5)
        )
    }
}

@MainActor
private func waitUntilTrue(
    timeout: Duration = .seconds(2),
    _ condition: @MainActor () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("等待条件超时")
            return
        }
        try await Task.sleep(for: .milliseconds(5))
    }
}
