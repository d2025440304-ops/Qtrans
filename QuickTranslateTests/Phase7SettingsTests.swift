import Foundation
import Testing
@testable import QuickTranslate

/// Phase 7 设置：默认目标语言持久化与旧方向迁移、常用方案、面板唤起恢复、方向占位文案。
/// 串行执行：个别用例会临时写标准域的默认目标键（ViewModel 从标准域读设置）。
@Suite(.serialized)
@MainActor
struct Phase7SettingsTests {
    /// 每个测试独立的 UserDefaults 域，避免互相污染与写入用户真实配置。
    private func makeDefaults() -> UserDefaults {
        let name = "phase7-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("未设置时默认目标语言为 nil（自动中英互译）")
    func defaultTargetIsNilWhenUnset() {
        let settings = AppSettings(defaults: makeDefaults())
        #expect(settings.defaultTargetLanguageCode == nil)
    }

    @Test("默认目标语言持久化往返：新键写入后原值读回")
    func defaultTargetRoundTrip() {
        let defaults = makeDefaults()
        var settings = AppSettings(defaults: defaults)
        settings.defaultTargetLanguageCode = "ja"
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == "ja")
        settings.defaultTargetLanguageCode = nil
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == nil)
    }

    @Test("旧方向键迁移：toEnglish/toChinese 映射为目标语言代码")
    func legacyDirectionMigratesToTargetCode() {
        let defaults = makeDefaults()
        defaults.set("toEnglish", forKey: AppSettings.defaultDirectionKey)
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == "en")

        defaults.set("toChinese", forKey: AppSettings.defaultDirectionKey)
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == "zh-CN")

        defaults.set("auto", forKey: AppSettings.defaultDirectionKey)
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == nil)
    }

    @Test("非法持久化值回退为自动")
    func invalidStoredValueFallsBackToNil() {
        let defaults = makeDefaults()
        defaults.set("en2zh", forKey: AppSettings.defaultDirectionKey)
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == nil)

        defaults.set("xx", forKey: AppSettings.defaultTargetLanguageKey)
        #expect(AppSettings(defaults: defaults).defaultTargetLanguageCode == nil)
    }

    @Test("applyDefaultTarget 清除上一轮会话的临时切换（含源语言锁定）")
    func applyDefaultTargetReplacesSessionOverride() {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        vm.sourceLanguageOverride = "ja"
        vm.targetLanguageOverride = "en"
        vm.applyDefaultTarget(nil)
        #expect(vm.targetLanguageOverride == nil)
        #expect(vm.sourceLanguageOverride == nil)

        vm.applyDefaultTarget("ko")
        #expect(vm.targetLanguageOverride == "ko")
        #expect(vm.sourceLanguageOverride == nil)
        vm.cancel()
    }

    @Test("applyPreset 同时锁定源语言与目标语言")
    func applyPresetSetsOverrides() {
        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        vm.applyPreset(TranslationPreset(sourceCode: "ja", targetCode: "zh-CN"))
        #expect(vm.sourceLanguageOverride == "ja")
        #expect(vm.targetLanguageOverride == "zh-CN")
        vm.cancel()
    }

    @Test("⌘L 循环：自动 → 默认目标 → 英文 → 中文 → 自动")
    func cycleTargetOverrideOrder() {
        // cycleTargetOverride 读标准域的默认目标语言（与 ViewModel 其他设置读法一致），测试后清理。
        UserDefaults.standard.set("ja", forKey: AppSettings.defaultTargetLanguageKey)
        defer { UserDefaults.standard.removeObject(forKey: AppSettings.defaultTargetLanguageKey) }

        let vm = TranslationViewModel(
            service: TranslationService(provider: MockProvider(result: "x")),
            debounce: .milliseconds(30)
        )
        #expect(vm.targetLanguageOverride == nil)
        vm.cycleTargetOverride()
        #expect(vm.targetLanguageOverride == "ja")
        vm.cycleTargetOverride()
        #expect(vm.targetLanguageOverride == "en")
        vm.cycleTargetOverride()
        #expect(vm.targetLanguageOverride == "zh-CN")
        vm.cycleTargetOverride()
        #expect(vm.targetLanguageOverride == nil)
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

        vm.applyDefaultTarget(nil)
        vm.inputText = "hello"
        vm.inputText = ""
        // 无默认目标语言落回传统自动文案（测试机标准域新键未设置）。
        #expect(vm.directionText == "自动检测 · 中英互译")
        vm.cancel()
    }

    @Test("pendingDirectionText 各分支")
    func pendingDirectionTextCases() {
        #expect(TranslationViewModel.pendingDirectionText(for: nil) == "自动检测 · 中英互译")
        #expect(TranslationViewModel.pendingDirectionText(for: "en") == "中文 → English")
        #expect(TranslationViewModel.pendingDirectionText(for: "zh-CN") == "English → 中文")
        #expect(TranslationViewModel.pendingDirectionText(for: "ja") == "自动检测 → 日本語")
        #expect(
            TranslationViewModel.pendingDirectionText(for: nil, defaultTarget: "ko")
                == "自动检测 → 한국어"
        )
    }

    @Test("源目标相同时方向文案标注原文")
    func directionTextIdentity() {
        #expect(TranslationViewModel.directionText(source: "zh-CN", target: "zh-CN") == "简体中文（原文）")
        #expect(TranslationViewModel.directionText(source: "ja", target: "zh-CN") == "日本語 → 简体中文")
    }
}
