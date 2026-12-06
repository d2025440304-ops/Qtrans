import SwiftUI

/// 翻译：默认方向、响应速度、单词词典与 Provider 策略。
struct TranslationSettingsView: View {
    @AppStorage(AppSettings.defaultDirectionKey)
    private var defaultDirection: TranslationDirection = .auto
    @AppStorage(AppSettings.debounceKey)
    private var debounce: TranslationDebounce = .balanced
    @AppStorage(AppSettings.showDictionaryKey)
    private var showDictionary = true

    var body: some View {
        Form {
            Section {
                Picker("默认方向", selection: $defaultDirection) {
                    ForEach(TranslationDirection.allCases, id: \.self) { direction in
                        Text(direction.displayName).tag(direction)
                    }
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("方向")
            } footer: {
                SettingsHint(text: "翻译面板内按 ⌘L 或点击方向标签可临时切换，仅本次会话生效；下次唤起恢复这里的方向。")
            }

            Section {
                Picker("输入防抖", selection: $debounce) {
                    ForEach(TranslationDebounce.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("响应速度")
            } footer: {
                SettingsHint(text: "越灵敏，输入过程中越早发起请求；越省流，请求越少。粘贴与立即翻译始终跳过防抖。")
            }

            Section {
                Toggle("显示单词词典卡片", isOn: $showDictionary)
            } header: {
                Text("单词模式")
            } footer: {
                SettingsHint(text: "单词的译文与音标、词性释义在同一次请求中返回；关闭后只显示译文。")
            }

            Section {
                LabeledContent("当前链路") {
                    Text("Google → LDFY → MyMemory")
                        .font(.system(.callout, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                LabeledContent("策略") {
                    Text("首选立即发起，兜底错峰接力")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("翻译引擎")
            } footer: {
                SettingsHint(text: "首选端点成功后会立即取消其余请求；失败端点进入 60 秒冷却期，恢复后自动回归。LDFY 需要 API Key。")
            }
        }
        .formStyle(.grouped)
    }
}
