import SwiftUI

/// 翻译：默认目标语言、常用方案、面板布局、响应速度、单词词典与 Provider 策略。
struct TranslationSettingsView: View {
    @AppStorage(AppSettings.defaultTargetLanguageKey)
    private var defaultTargetCode: String = AppSettings().defaultTargetLanguageCode ?? ""
    @AppStorage(AppSettings.panelLayoutKey)
    private var panelLayoutRaw: String = PanelLayoutMode.vertical.rawValue
    @AppStorage(AppSettings.debounceKey)
    private var debounce: TranslationDebounce = .balanced
    @AppStorage(AppSettings.showDictionaryKey)
    private var showDictionary = true
    @AppStorage(AppSettings.ldfyEngineKey)
    private var ldfyEngineRaw: String = LdfyEngine.deepl.rawValue

    /// 常用方案列表（本地编辑态，增删即回写设置）。
    @State private var presets: [TranslationPreset] = AppSettings().translationPresets
    /// 新增方案的源语言（空串 = 自动检测）。
    @State private var draftSourceCode = ""
    /// 新增方案的目标语言。
    @State private var draftTargetCode = "zh-CN"

    private var panelLayout: Binding<PanelLayoutMode> {
        Binding(
            get: { PanelLayoutMode(rawValue: panelLayoutRaw) ?? .vertical },
            set: { panelLayoutRaw = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("默认翻译语言", selection: $defaultTargetCode) {
                    Text("自动（中英互译）").tag("")
                    ForEach(SupportedLanguage.allCases) { language in
                        Text(language.displayName).tag(language.code)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("方向")
            } footer: {
                SettingsHint(text: "输入任何语言都译成这里选的语言；输入本身已是该语言时原样显示。翻译面板内按 ⌘L 或点击方向标签可临时切换，仅本次会话生效，下次唤起恢复这里的设置。")
            }

            Section {
                ForEach(presets) { preset in
                    HStack {
                        Text(preset.displayName)
                        Spacer()
                        Button(role: .destructive) {
                            presets.removeAll { $0.id == preset.id }
                            savePresets()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("删除方案 \(preset.displayName)")
                    }
                }

                Picker("源语言", selection: $draftSourceCode) {
                    Text("自动检测").tag("")
                    ForEach(SupportedLanguage.allCases) { language in
                        Text(language.displayName).tag(language.code)
                    }
                }
                .pickerStyle(.menu)

                Picker("目标语言", selection: $draftTargetCode) {
                    ForEach(SupportedLanguage.allCases) { language in
                        Text(language.displayName).tag(language.code)
                    }
                }
                .pickerStyle(.menu)

                Button("添加方案") {
                    presets.append(TranslationPreset(
                        sourceCode: draftSourceCode.isEmpty ? nil : draftSourceCode,
                        targetCode: draftTargetCode
                    ))
                    savePresets()
                }
                .disabled(isDraftDuplicate)
            } header: {
                Text("常用方案")
            } footer: {
                SettingsHint(text: "在翻译面板的方向菜单中一键应用，不必每次切换。源语言选「自动检测」时按输入内容识别。")
            }

            Section {
                Picker("面板布局", selection: panelLayout) {
                    ForEach(PanelLayoutMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("布局")
            } footer: {
                SettingsHint(text: "上下布局：原文在上、译文在下。左右布局：译文在左、原文在右，词典卡在下方全宽显示；窗口窄于 600 时切换会自动加宽。")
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
                Picker("LDFY 引擎", selection: $ldfyEngineRaw) {
                    ForEach(LdfyEngine.allCases) { engine in
                        Text(engine.displayName).tag(engine.code)
                    }
                }
                .pickerStyle(.segmented)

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
                SettingsHint(text: "首选端点成功后会立即取消其余请求；失败端点进入 60 秒冷却期，恢复后自动回归。LDFY 需要 API Key；各引擎额度独立计费，某引擎用完时在这里切换即可恢复（DeepL 质量最佳，额度见服务商控制台）。")
            }
        }
        .formStyle(.grouped)
    }

    /// 新增方案是否与已有方案重复（源、目标都相同视为重复）。
    private var isDraftDuplicate: Bool {
        presets.contains {
            $0.sourceCode == (draftSourceCode.isEmpty ? nil : draftSourceCode)
                && $0.targetCode == draftTargetCode
        }
    }

    /// 把编辑中的方案列表回写到设置存储。
    private func savePresets() {
        var settings = AppSettings()
        settings.translationPresets = presets
    }
}
