# QuickTranslate - TODO / 架构待办

记录「不阻碍当前任务，但值得跟进」的问题。不擅自扩大任务范围，仅在对应阶段处理。

## 待办列表

### [已解决] 开发环境
- [x] ~~安装完整 Xcode~~：**Xcode 26.6 已安装并激活**（`xcode-select -p` 指向 /Applications/Xcode.app，SDK 26.5，Swift 6.3.3）。

### [已解决] Phase 2 翻译核心（738a715）
- [x] ~~实现 `GoogleTranslateProvider`~~：`translate.googleapis.com/translate_a/single?client=gtx`，嵌套 JSON 解析（`static parse` 可单测）
- [x] ~~错误处理~~：网络失败/超时/非 200 → `TranslationError.network`；用户看到"翻译失败，请检查网络后重试"
- [x] ~~LanguageDetector~~：`NLLanguageRecognizer` 本地检测（en/zh-CN/ja/ko 等）
- [x] ~~TranslationViewModel~~：250ms debounce + 请求取消 + 加载/错误状态
- [x] ~~真实联网验证~~：zh→en 0.19s / en→zh 0.16s
- [ ] 待办：非官方端点随时可能变动 → 若失效，切换到官方 Cloud Translation API / DeepL / 本地词典（协议抽象已就位）

### [待用户实测] 翻译交互
- [ ] **请实测**：App 已运行（最新构建），按 ⌃⌘M 弹出窗口 → 输入中文应自动翻译成英文（默认 zh→en），Esc 关闭
- [ ] **Phase 1 窗口交互**（如未测）：按 ⌃⌘M 弹出/聚焦，再按一次关闭

### [已解决] Phase 5 词典数据源（ADR-012）
- [x] ~~决策词典数据源~~：**复用 gtx 端点 `dt=bd`/`dt=rm`**（2026-09-16）。单词模式已上线：音标（源词 IPA/拼音）+ 词性分组释义 + 系统语音朗读，渐进增强不阻塞译文上屏。
- [ ] 待办：例句展示（gtx 不提供，需本地词典 / AI 结构化输出，需求出现再评估）

### [Phase 7 前] 设置细节
- [ ] 默认方向为 zh→en（ADR-003）→ 设置页须支持双向切换（语料已覆盖双向）
- [ ] 热键冲突检测与提示（⌃⌘M 默认值，见 AppDefaults.Hotkey）
- [ ] 隐私提示：免费端点将文本发送至 Google 服务器（与官方 API 等价），设置页明示

### [Phase 3] 性能测量
- [ ] Instruments 已可用（Xcode 26.6）；建立可重复延迟基准（Hotkey→Window、翻译延迟）；当前已埋点 `AppLogger.perf`

### [Phase 2] 翻译质量测试工具
- [ ] 实现读取 `Tests/Fixtures/translation_cases.json` 的评估 runner：校验 mustPreserve 全部命中 + expectedKeywords 命中率，输出报告

## 历史

- 2026-08-16：项目启动。文档基线提交（c2cfa93）。ADR-001~010 记录于 docs/DECISIONS.md。
- 2026-08-16：Xcode 26.6 安装完成。实测免费 Google 端点可用；Apple Translation.framework 本机模型未安装。新增 ADR-011，ADR-002 标记 Superseded。
- 2026-08-17：**Phase 0 完成**（6e7be11）：工程骨架、菜单栏应用壳、Logger。
- 2026-08-17：**Phase 1 完成**（5eb0c84）：热键、即时窗口、输入聚焦、Esc 关闭、延迟埋点。
- 2026-08-17：**Phase 2 完成**（738a715）：翻译服务（免 Key Google 端点）、语言检测、debounce+取消、错误映射。实测翻译延迟 0.16~0.35s，16 项测试全过。
