import Foundation
import Testing
@testable import QuickTranslate

/// Phase 7 设置：翻译方向持久化、面板唤起恢复默认方向、方向占位文案。
@MainActor
struct Phase7SettingsTests {
    /// 每个测试独立的 UserDefaults 域，避免互相污染与写入用户真实配置。
    private func makeDefaults() -> UserDefaults {
        let name = "phase7-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("未设置时默认方向为 auto（ADR-003 zh→en 由 auto 承担）")
    func defaultDirectionIsAuto() {
        let settings = AppSettings(defaults: makeDefaults())
        #expect(settings.defaultDirection == .auto)
    }

    @Test("方向持久化往返：写入后原值读回")
    func directionRoundTrip() {
        let defaults = makeDefaults()
        var settings = AppSettings(defaults: defaults)
        settings.defaultDirection = .toChinese
        #expect(AppSettings(defaults: defaults).defaultDirection == .toChinese)
        settings.defaultDirection = .toEnglish
        #expect(AppSettings(defaults: defaults).defaultDirection == .toEnglish)
        #expect(defaults.string(forKey: AppSettings.defaultDirectionKey) == "toEnglish")
    }

    @Test("非法持久化值回退 auto")
    func invalidStoredValueFallsBackToAuto() {
        let defaults = makeDefaults()
        defaults.set("en2zh", forKey: AppSettings.defaultDirectionKey)
        #expect(AppSettings(defaults: defaults).defaultDirection == .auto)
    }

    @Test("方向映射到面板覆盖值")
    func directionMapsToTargetOverride() {
        #expect(TranslationDirection.auto.targetOverride == nil)
        #expect(TranslationDirection.toEnglish.targetOverride == "en")
        #expect(TranslationDirection.toChinese.targetOverride == "zh-CN")
    }

    @Test("applyDefaultDirection 清除上一轮临时切换")
    func applyDefaultDirectionReplacesSessionOverride() {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        vm.targetLanguageOverride = "en"
        vm.applyDefaultDirection(.auto)
        #expect(vm.targetLanguageOverride == nil)
        vm.applyDefaultDirection(.toChinese)
        #expect(vm.targetLanguageOverride == "zh-CN")
        vm.cancel()
    }

    @Test("清空输入后方向占位文案反映当前覆盖")
    func pendingDirectionTextReflectsOverride() {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        vm.targetLanguageOverride = "en"
        vm.inputText = "hello"
        vm.inputText = ""
        #expect(vm.directionText == "中文 → English")

        vm.applyDefaultDirection(.auto)
        vm.inputText = "hello"
        vm.inputText = ""
        #expect(vm.directionText == "自动检测 · 中英互译")
        vm.cancel()
    }

    @Test("pendingDirectionText 各分支")
    func pendingDirectionTextCases() {
        #expect(TranslationViewModel.pendingDirectionText(for: nil) == "自动检测 · 中英互译")
        #expect(TranslationViewModel.pendingDirectionText(for: "en") == "中文 → English")
        #expect(TranslationViewModel.pendingDirectionText(for: "zh-CN") == "English → 中文")
        #expect(TranslationViewModel.pendingDirectionText(for: "ja") == "自动检测 · 中英互译")
    }
}
